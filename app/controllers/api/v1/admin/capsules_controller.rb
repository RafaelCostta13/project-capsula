module Api
  module V1
    module Admin
      class CapsulesController < BaseController
        SORT_FIELDS = %w[created_at name opening_date].freeze
        FILTER_FIELDS = %w[q state opening_date sort direction page per_page].freeze
        MAX_PAGE = (2**31) - 1

        before_action :require_capsule_session

        rescue_from Administration::Flow::InvalidCapsule, with: :invalid_input
        rescue_from Administration::Flow::CapsuleNotFound, with: :not_found
        rescue_from Administration::Flow::Conflict, ActiveRecord::StaleObjectError, with: :version_conflict
        rescue_from Administration::Flow::PublicationIncomplete, with: :publication_incomplete
        rescue_from Administration::Flow::CapsuleParametersMissing, with: :crypto_parameters_missing
        rescue_from CapsuleKeyParameter::Unavailable, with: :crypto_parameters_unavailable
        rescue_from Administration::CoverImage::Invalid, with: :invalid_cover
        rescue_from Administration::ThumbnailFiles::Unavailable, Administration::CoverImage::Unavailable, with: :storage_unavailable

        def index
          result = flow.with_session(@session, "capsules.read") do
            query = request.env.fetch("capsule.admin.query")
            scope = filtered_capsules(query)
            page = query_integer(query, "page", 1, MAX_PAGE)
            per_page = query_integer(query, "per_page", 25, 100)
            rows = scope.includes(:cover, :first_publication).offset((page - 1) * per_page).limit(per_page + 1).to_a
            { capsules: rows.first(per_page).map { |capsule| metadata(capsule) },
              pagination: { page:, per_page:, has_more: rows.size > per_page } }
          end
          render json: result
        end

        def show
          capsule = flow.with_session(@session, "capsules.read") { Capsule.find_by(id: capsule_id) || raise(Administration::Flow::CapsuleNotFound) }
          render json: { capsule: metadata(capsule) }
        end

        def create
          body = input.dup
          proof = body.delete("authorization_token")
          capsule = flow.create_capsule(@session, editable_attributes(body), proof:)
          render json: { capsule: metadata(capsule) }, status: :created
        end

        def show_crypto_parameters
          parameters = flow.read_capsule_parameters(@session, capsule_id)
          render body: parameters.export_json, content_type: "application/json"
        end

        def export_crypto_parameters
          parameters = flow.read_capsule_parameters(@session, capsule_id, export: true)
          send_data parameters.export_json, type: "application/json", disposition: "attachment",
            filename: "capsule-#{parameters.capsule_id}-g1.json"
        end

        def backfill_crypto_parameters
          body = input
          raise InvalidInput unless (body.keys - %w[authorization_token]).empty?

          parameters = flow.backfill_capsule_parameters(@session, capsule_id, proof: body["authorization_token"])
          render body: parameters.export_json, content_type: "application/json"
        end

        def update
          body = input.dup
          version = body.delete("lock_version")
          proof = body.delete("authorization_token")
          validate_version!(version)
          raise InvalidInput unless body.present?

          capsule = flow.update_capsule(@session, capsule_id, attributes: editable_attributes(body), version:, proof:)
          render json: { capsule: metadata(capsule) }
        end

        def transition
          action = request.path_parameters.fetch(:transition)
          reason_required = %w[suspend unpublish].include?(action)
          body = input.except("authorization_token")
          keys = reason_required ? %w[lock_version reason] : %w[lock_version]
          raise InvalidInput unless body.keys.sort == keys

          version = validate_version!(body["lock_version"])
          proof = input["authorization_token"]

          reason = body["reason"]
          if reason_required
            raise InvalidInput unless reason.is_a?(String) && reason.valid_encoding? && !reason.include?("\0") &&
              reason.strip.present? && reason.length <= 500
          end

          capsule = flow.transition_capsule(@session, capsule_id, action:, version:, proof:, reason: reason&.strip)
          render json: { capsule: metadata(capsule) }
        end

        def replace_cover
          raw_version = request.headers["X-Capsule-Version"]
          raise InvalidInput unless /\A(?:0|[1-9][0-9]{0,18})\z/.match?(raw_version.to_s)

          version = validate_version!(raw_version.to_i)
          capsule = flow.replace_capsule_cover(@session, capsule_id, version:, bytes: request.env.fetch("capsule.admin.cover"),
            proof: request.headers["X-Admin-Authorization"])
          render json: { capsule: metadata(capsule) }
        end

        def show_cover
          bytes = flow.read_capsule_cover(@session, capsule_id)
          response.set_header("X-Content-Type-Options", "nosniff")
          send_data bytes, type: Administration::CoverImage::CONTENT_TYPE, disposition: "inline"
        end

        def remove_cover
          body = input
          raise InvalidInput unless body.except("authorization_token").keys == [ "lock_version" ]

          version = validate_version!(body["lock_version"])
          capsule = flow.remove_capsule_cover(@session, capsule_id, version:, proof: body["authorization_token"])
          render json: { capsule: metadata(capsule) }
        end

        private

        def require_capsule_session
          require_session(csrf: !request.get?)
        end

        def capsule_id
          id = request.path_parameters.fetch(:id)
          raise Administration::Flow::CapsuleNotFound unless Capsule::UUID_FORMAT.match?(id)

          id.downcase
        end

        def editable_attributes(body)
          raise InvalidInput unless (body.keys - Capsule::EDITABLE_FIELDS).empty?

          %w[name description currency].each do |key|
            value = body[key]
            raise InvalidInput unless value.nil? || (value.is_a?(String) && value.valid_encoding? && !value.include?("\0"))
          end
          price = body["price_cents"]
          raise InvalidInput unless price.nil? || (price.is_a?(Integer) && price.between?(1, Capsule::MAX_INTEGER))

          unless body["opening_date"].nil?
            date = civil_date!(body.fetch("opening_date"))
            raise InvalidInput unless date > Capsule.today

            body = body.merge("opening_date" => date)
          end

          body
        end

        def civil_date!(value)
          Capsule.civil_date(value) || raise(InvalidInput)
        end

        def filtered_capsules(query)
          raise InvalidInput unless (query.keys - FILTER_FIELDS).empty?

          sort = query.fetch("sort", "created_at")
          direction = query.fetch("direction", "desc")
          raise InvalidInput unless SORT_FIELDS.include?(sort) && %w[asc desc].include?(direction)
          raise InvalidInput if query.key?("state") && !Capsule::STATES.include?(query["state"])

          scope = Capsule.order(Capsule.arel_table[sort].public_send(direction).nulls_last, id: direction)
          scope = scope.where(state: query["state"]) if query.key?("state")
          scope = scope.where(opening_date: civil_date!(query["opening_date"])) if query.key?("opening_date")
          if query.key?("q")
            name = query.fetch("q").strip
            raise InvalidInput if name.empty? || name.length > 150 || name.include?("\0")

            scope = scope.where("name ILIKE ?", "%#{Capsule.sanitize_sql_like(name)}%")
          end
          scope
        end

        def query_integer(query, key, default, limit)
          raw = query[key]
          return default unless raw

          raise InvalidInput unless /\A[1-9][0-9]{0,9}\z/.match?(raw) && raw.to_i <= limit

          raw.to_i
        end

        def metadata(capsule)
          capsule.as_json(only: %i[id name description opening_date price_cents currency state lock_version created_by_admin_id
            created_at updated_at]).merge(
              first_published_at: capsule.first_publication&.published_at,
              last_participation_date: capsule.last_participation_date,
              cover: capsule.cover&.metadata,
              publication_issues: capsule.publication_issues,
              commercially_available: false
            )
        end

        def validate_version!(version)
          raise InvalidInput unless version.is_a?(Integer) && version.between?(0, Capsule::MAX_INTEGER)

          version
        end

        def publication_incomplete(error)
          render json: { error: { code: "publication_incomplete", message: "Requisitos de publicação pendentes.",
            fields: error.issues } }, status: :unprocessable_content
        end

        def invalid_cover
          failure(422, code: "invalid_capsule_cover", message: "Imagem de capa inválida.")
        end

        def storage_unavailable
          failure(503, code: "capsule_cover_unavailable", message: "Capa temporariamente indisponível.")
        end

        def not_found
          failure(404)
        end

        def crypto_parameters_missing
          failure(409, code: "capsule_parameters_missing", message: "A cápsula ainda não possui parâmetros criptográficos.")
        end

        def crypto_parameters_unavailable
          failure(503, code: "capsule_parameters_unavailable", message: "Parâmetros criptográficos temporariamente indisponíveis.")
        end

        def version_conflict
          failure(409, code: "capsule_conflict", message: "Versão desatualizada ou operação incompatível.")
        end
      end
    end
  end
end
