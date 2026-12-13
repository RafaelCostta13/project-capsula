module Api
  module V1
    class CatalogController < ApplicationController
      class InvalidQuery < StandardError; end

      COLUMNS = %i[id name description price_cents currency opening_date state cover_id].freeze
      FILTERS = %w[q opening_date opening_from opening_to sort direction page per_page].freeze
      SORT_FIELDS = %w[opening_date name price_cents].freeze
      OPERATIONS = { "index" => :list, "show" => :detail }.freeze

      before_action :reserve_quota

      rescue_from InvalidQuery, with: :invalid_query
      rescue_from ActiveRecord::ActiveRecordError, Authentication::Configuration::Invalid,
        with: :unavailable
      rescue_from ActiveRecord::RecordNotFound, with: :not_found

      def index
        query = request.env.fetch("capsule.catalog.query")
        raise InvalidQuery unless (query.keys - FILTERS).empty?

        page = query_integer(query, "page", 1, 1000)
        per_page = query_integer(query, "per_page", 25, 100)
        rows = filtered_capsules(query).offset((page - 1) * per_page).limit(per_page + 1).to_a
        today = Capsule.today
        render json: { capsules: rows.first(per_page).map { |capsule| serialize(capsule, today:) },
          pagination: { page:, per_page:, has_more: rows.size > per_page } }
      end

      def show
        capsule = PublicCapsule.select(*COLUMNS).find(capsule_id)
        render json: { capsule: serialize(capsule, today: Capsule.today) }
      end

      private

      def reserve_quota
        configuration = request.env.fetch("capsule.catalog.configuration")
        limiter = Authentication::RateLimiter.new(configuration)
        wait = limiter.reserve_catalog(OPERATIONS.fetch(action_name), ip: request.env.fetch("capsule.catalog.ip"))
        return unless wait

        response.set_header("Retry-After", wait.to_s)
        render json: AuthenticationHttp.error(429), status: :too_many_requests
      end

      def filtered_capsules(query)
        sort = query.fetch("sort", "opening_date")
        direction = query.fetch("direction", "asc")
        raise InvalidQuery unless SORT_FIELDS.include?(sort) && %w[asc desc].include?(direction)

        exact, from, to = %w[opening_date opening_from opening_to].map do |field|
          Capsule.civil_date(query.fetch(field)) || raise(InvalidQuery) if query.key?(field)
        end
        raise InvalidQuery if (exact && (from || to)) || (from && to && from > to)

        scope = PublicCapsule.select(*COLUMNS).order(sort => direction, id: direction)
        scope = scope.where(opening_date: exact) if exact
        scope = scope.where(opening_date: from..to) if from || to
        return scope unless query.key?("q")

        name = query.fetch("q").strip
        raise InvalidQuery unless name.length.between?(1, 150)

        scope.where("name ILIKE ?", "%#{PublicCapsule.sanitize_sql_like(name)}%")
      end

      def query_integer(query, key, default, maximum)
        return default unless query.key?(key)

        raw = query.fetch(key)
        raise InvalidQuery unless /\A[1-9][0-9]{0,3}\z/.match?(raw) && raw.to_i <= maximum

        raw.to_i
      end

      def capsule_id
        id = request.path_parameters.fetch(:id)
        raise ActiveRecord::RecordNotFound unless Capsule::UUID_FORMAT.match?(id)

        id
      end

      def serialize(capsule, today:)
        last_date = Capsule.last_participation_date(capsule.opening_date)
        capsule.as_json(only: COLUMNS - [ :cover_id ]).merge(
          cover_url: Administration::ThumbnailFiles.url(capsule.cover_id),
          last_participation_date: last_date,
          participation_window_available: today <= last_date,
          commercial_available: false
        )
      end

      def invalid_query
        render json: AuthenticationHttp.error(422, code: "invalid_catalog_query", message: "Parâmetros do catálogo inválidos."),
          status: :unprocessable_content
      end

      def not_found
        render json: AuthenticationHttp.error(404), status: :not_found
      end

      def unavailable
        render json: AuthenticationHttp.error(503, code: "catalog_unavailable", message: "Catálogo temporariamente indisponível."),
          status: :service_unavailable
      end
    end
  end
end
