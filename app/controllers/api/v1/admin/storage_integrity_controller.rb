module Api
  module V1
    module Admin
      class StorageIntegrityController < BaseController
        before_action { require_session(csrf: false) }

        UUID = /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/i
        FIELDS = %i[id encrypted_object_id storage_role category severity state first_seen_at last_seen_at
          occurrences error_code resolved_at].freeze

        def health
          authorized { render json: EncryptedStorage::Integrity::Indicators.read(EncryptedStorage::Integrity::Policy.new) }
        end

        def index
          authorized do
            query = request.env.fetch("capsule.admin.query", {})
            scope, limit = incident_page(query)
            incidents = scope.order(last_seen_at: :desc, id: :desc).limit(limit + 1).to_a
            next_cursor = cursor(incidents[limit - 1]) if incidents.size > limit
            render json: { incidents: incidents.first(limit).map { |incident| projection(incident) }, next_cursor: }
          end
        end

        def show
          authorized do
            incident = EncryptedStorageIncident.find_by(id: params[:id]) if UUID.match?(params[:id].to_s)
            if incident
              render json: projection(incident)
            else
              failure(404, code: "storage_incident_not_found")
            end
          end
        end

        private

        def authorized(&block)
          flow.with_session(@session, Administration::Policy::STORAGE_INTEGRITY, &block)
        end

        def incident_page(query)
          limit = Integer(query.fetch("limit", "25"), 10, exception: false)
          filters = {
            "state" => %w[open resolved], "category" => EncryptedStorage::Integrity::Incidents::CATEGORIES,
            "severity" => EncryptedStorage::Integrity::Incidents::SEVERITIES, "storage_role" => %w[primary secondary]
          }
          raise InvalidInput unless limit&.between?(1, 100) && (query.keys - [ *filters.keys, "limit", "cursor" ]).empty?

          scope = EncryptedStorageIncident.all
          filters.each do |key, values|
            next unless query.key?(key)
            raise InvalidInput unless values.include?(query[key])

            scope = scope.where(key => query[key])
          end
          if query["cursor"]
            time, id = decode_cursor(query["cursor"])
            scope = scope.where("(last_seen_at, id) < (?, ?)", time, id)
          end
          [ scope, limit ]
        end

        def cursor(incident)
          Base64.urlsafe_encode64("#{incident.last_seen_at.utc.iso8601(6)}|#{incident.id}", padding: false)
        end

        def decode_cursor(value)
          raise InvalidInput unless value.bytesize.between?(1, 100)

          time, id, extra = Base64.urlsafe_decode64(value).split("|", -1)
          raise InvalidInput unless time && id && !extra && UUID.match?(id)

          [ Time.iso8601(time), id ]
        rescue ArgumentError
          raise InvalidInput
        end

        def projection(incident)
          incident.as_json(only: FIELDS)
        end
      end
    end
  end
end
