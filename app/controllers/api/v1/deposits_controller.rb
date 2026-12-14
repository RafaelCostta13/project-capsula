module Api
  module V1
    class DepositsController < ApplicationController
      include BrowserSessionCookies

      class InvalidInput < StandardError; end
      class InvalidState < StandardError; end

      FIELDS = %i[id capsule_id title status created_at updated_at].freeze
      VIDEO_FIELDS = %i[id deposit_id byte_size content_type status uploaded_at expires_at].freeze

      VIDEO_VALIDATION_FIELDS = %i[duration_ms width height video_codec audio_codec frame_rate container_format validated_at
        validation_error_code].freeze
      VIDEO_PROFILE_FIELDS = %i[video_profile compatibility_status compatibility_error_code].freeze
      RESULT_FIELDS = %i[byte_size content_type duration_ms width height video_codec audio_codec frame_rate].freeze

      before_action :require_session

      rescue_from ActiveRecord::ActiveRecordError, Authentication::Configuration::Invalid, with: :unavailable
      rescue_from ActiveRecord::RecordNotFound, with: :not_found
      rescue_from InvalidInput, ActiveRecord::RecordInvalid, with: :invalid_input
      rescue_from Deposit::CapsuleUnavailable, InvalidState, with: :conflict
      rescue_from DepositVideoMultipart::InvalidBody, with: -> { failure(400) }
      rescue_from DepositVideoMultipart::InvalidFile, DepositVideos::Upload::InvalidVideo, with: :invalid_video
      rescue_from DepositVideoMultipart::UnsupportedMedia, with: :invalid_video_media
      rescue_from DepositVideoMultipart::TooLarge, with: -> { failure(413) }
      rescue_from DepositVideos::Upload::Ineligible, DepositVideos::ValidationRequest::Conflict, with: :conflict
      rescue_from DepositVideos::ValidationRequest::Unavailable, DepositVideos::ValidationConfiguration::Invalid, with: :validation_unavailable
      rescue_from DepositVideos::Upload::Conflict, with: :video_conflict
      rescue_from Storage::Errors::Error, DepositVideoMultipart::Unavailable, with: :video_unavailable

      rescue_from DepositVideos::ProcessingRequest::Failure, with: :processing_failure

      rescue_from DepositVideos::FinalContent::Failure, with: :final_content_failure

      def create
        body = request.env.fetch("capsule.deposits.input")
        raise InvalidInput unless (body.keys - %w[capsule_id title]).empty? && uuid?(body["capsule_id"])

        deposit = Deposit.start!(user: @session.user, capsule_id: body["capsule_id"], title: title(body))
        render json: { deposit: serialize(deposit) }, status: :created
      end

      def index
        query = request.env.fetch("capsule.deposits.query")
        raise InvalidInput unless (query.keys - %w[capsule_id page per_page]).empty?

        page = page_value(query, "page", 1, 1000)
        per_page = page_value(query, "per_page", 25, 100)
        scope = deposits.order(created_at: :desc, id: :desc)
        if query.key?("capsule_id")
          raise InvalidInput unless uuid?(query["capsule_id"])

          scope = scope.where(capsule_id: query["capsule_id"])
        end
        rows = scope.offset((page - 1) * per_page).limit(per_page + 1).to_a
        render json: { deposits: rows.first(per_page).map { |deposit| serialize(deposit) },
          pagination: { page:, per_page:, has_more: rows.size > per_page } }
      end

      def show
        render json: { deposit: serialize(find_deposit) }
      end

      def update
        deposit = find_deposit
        body = request.env.fetch("capsule.deposits.input")
        raise InvalidInput unless body.keys == [ "title" ]

        deposit.with_lock do
          raise InvalidState unless deposit.status == "draft"

          deposit.update!(title: title(body))
        end
        render json: { deposit: serialize(deposit) }
      end

      def show_video
        deposit = find_deposit(:deposit_id)
        video, processing, content = final_video(deposit)
        fields = video.as_json(only: VIDEO_FIELDS + VIDEO_VALIDATION_FIELDS + VIDEO_PROFILE_FIELDS)
        fields["frame_rate"] = video.frame_rate&.to_f
        fields["ready_for_preview"] = content.present?
        fields["preview"] = content&.preview("/api/v1/deposits/#{deposit.id}/video/preview")
        fields["processing"] = processing && serialize_processing(processing)
        approval = video.approval
        fields["approval"] = DepositVideos::Approval.serialize(approval, video) if content&.approved?(approval)
        fields["approval"] ||= nil
        fields["approval_status"] = fields["approval"] ? "approved" : "pending"
        render json: { video: fields }
      end

      def preview_video
        deposit = find_deposit(:deposit_id)
        video, _, content = final_video(deposit)
        raise DepositVideos::FinalContent::Failure, "video_preview_unavailable" unless content

        storage = Storage::Registry.fetch(:temporary_videos)
        interval = requested_range(content)
        stream = DepositVideos::PreviewStream.new(storage, content, interval)
        stream.confirm_remote!
        raise ActiveRecord::RecordNotFound unless video.expires_at.future?

        response.set_header("Accept-Ranges", "bytes")
        response.set_header("ETag", content.etag)
        response.set_header("Content-Disposition", "inline")
        response.set_header("Content-Security-Policy", "frame-ancestors 'self'")
        response.set_header("Cross-Origin-Resource-Policy", "same-origin")

        if interval == :unsatisfiable
          response.set_header("Content-Range", "bytes */#{content.size}")
          return head :range_not_satisfiable
        end

        response.content_type = "video/mp4"
        response.charset = false
        response.set_header("Content-Length", (interval ? interval.size : content.size).to_s)
        if request.head?
          self.response_body = ""
        else
          if interval
            self.status = :partial_content
            response.set_header("Content-Range", "bytes #{interval.begin}-#{interval.end}/#{content.size}")
          end
          self.response_body = stream
        end
      end

      def approve_video
        deposit = find_deposit(:deposit_id)
        body = request.env.fetch("capsule.deposits.input")
        version, digest = body.values_at("content_version_id", "content_sha256")
        unless body.keys.sort == %w[content_sha256 content_version_id] && uuid?(version) &&
            digest.is_a?(String) && Storage::Service::SHA256.match?(digest)
          raise InvalidInput
        end

        approval, video, created = DepositVideos::Approval.new(deposit).approve(version, digest)
        render json: DepositVideos::Approval.serialize(approval, video), status: created ? :created : :ok
      end

      def show_approval
        video, _, content = final_video(find_deposit(:deposit_id))
        approval = video.approval
        raise ActiveRecord::RecordNotFound unless content&.approved?(approval)

        render json: DepositVideos::Approval.serialize(approval, video)
      end

      def revoke_approval
        DepositVideos::Approval.new(find_deposit(:deposit_id)).revoke
        head :no_content
      end

      def show_processing
        deposit = find_deposit(:deposit_id)
        processing = deposit.with_lock("FOR NO KEY UPDATE") { DepositVideos::ProcessingRequest.new(deposit).show }
        render json: { processing: serialize_processing(processing) }
      end

      def request_processing
        processing = DepositVideos::ProcessingRequest.new(find_deposit(:deposit_id)).enqueue
        render json: { processing: serialize_processing(processing) }, status: :accepted
      end

      def cancel_processing
        processing = DepositVideos::ProcessingRequest.new(find_deposit(:deposit_id)).cancel
        render json: { processing: serialize_processing(processing) }
      end

      def validate_video
        DepositVideos::ValidationRequest.manual(find_deposit(:deposit_id))
        head :accepted
      end

      def upload_video
        deposit = find_deposit(:deposit_id)
        input = request.env.fetch("capsule.deposits.video_upload")
        video, replaced = DepositVideoMultipart.open(*input) do |file|
          DepositVideos::Upload.new(deposit).call(file)
        end
        render json: { video: video.as_json(only: VIDEO_FIELDS) }, status: replaced ? :ok : :created
      end

      private

      def require_session
        configuration = request.env["capsule.auth.configuration"]
        return failure(403) unless configuration

        @session = Authentication::CustomerSessions.new(configuration).resolve(request.cookies[session_cookie])
        return failure(401) unless @session
        return failure(403) if !request.get? && !request.head? && !Authentication::SessionToken.csrf_valid?(@session, request.headers["X-CSRF-Token"])

        @session.touch_activity(configuration)
      end

      def final_video(deposit)
        video = DepositVideo.unexpired.find_by!(deposit_id: deposit.id)
        processing = video.processing
        content = DepositVideos::FinalContent.select(video, processing) if deposit.status == "draft"
        [ video, processing, content ]
      end

      def requested_range(content)
        return if request.head?

        validator = request.headers["If-Range"]
        return if validator && validator != content.etag

        DepositVideos::PreviewStream.range(request.headers["Range"], content.size)
      end

      def final_content_failure(error)
        failure(error.status, code: error.message, message: "Não foi possível realizar a operação com o vídeo.")
      end

      def deposits
        @session.user.deposits
      end

      def find_deposit(parameter = :id)
        id = request.path_parameters[parameter]
        raise ActiveRecord::RecordNotFound unless uuid?(id)

        deposits.find(id)
      end

      def uuid?(value)
        value.is_a?(String) && Capsule::UUID_FORMAT.match?(value)
      end

      def title(body)
        value = body["title"]
        return value if value.nil? || (value.is_a?(String) && value.valid_encoding? && !value.include?("\0") && value.length <= 150)

        raise InvalidInput
      end

      def page_value(query, key, default, maximum)
        raw = query[key]
        return default unless raw
        raise InvalidInput unless /\A[1-9][0-9]{0,3}\z/.match?(raw) && raw.to_i <= maximum

        raw.to_i
      end

      def serialize(deposit)
        deposit.as_json(only: FIELDS)
      end

      def serialize_processing(processing)
        result = RESULT_FIELDS.index_with { |field| processing.public_send("output_#{field}") }
        result.merge(id: processing.id, status: processing.status, operation: processing.operation,
          frame_rate: processing.output_frame_rate&.to_f, error_code: processing.processing_error_code)
      end

      def processing_failure(error)
        response.set_header("Retry-After", error.retry_after.to_s) if error.retry_after
        failure(error.status, code: error.message, message: "Não foi possível realizar a operação de processamento.")
      end

      def failure(status, **details)
        render json: AuthenticationHttp.error(status, **details), status:
      end

      def not_found
        failure(404)
      end

      def invalid_input
        failure(422, code: "invalid_deposit_data", message: "Dados do depósito inválidos.")
      end

      def conflict
        failure(409, code: "deposit_conflict", message: "Não foi possível realizar a operação no estado atual.")
      end

      def unavailable
        failure(503, code: "deposits_unavailable", message: "Depósitos temporariamente indisponíveis.")
      end

      def invalid_video
        failure(422, code: "invalid_video", message: "Envie um único arquivo de vídeo compatível.")
      end

      def invalid_video_media
        failure(415, message: "Use Content-Type multipart/form-data.")
      end

      def video_conflict
        failure(409, code: "deposit_video_conflict", message: "O vídeo foi alterado durante o envio.")
      end

      def validation_unavailable
        failure(503, code: "video_validation_unavailable", message: "Validação de vídeo temporariamente indisponível.")
      end

      def video_unavailable
        failure(503, code: "video_storage_unavailable", message: "Armazenamento de vídeo temporariamente indisponível.")
      end
    end
  end
end
