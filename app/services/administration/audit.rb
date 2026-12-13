module Administration
  class Audit
    def initialize(correlation: SecureRandom.uuid, origin: "admin_http")
      @correlation = correlation
      @origin = origin
    end

    def record(action, admin: nil, outcome: "success", resource: nil, field_changes: nil)
      actor_kind = @origin == "provision" ? "operator" : (admin ? "administrator" : "anonymous")
      resource_attributes = resource ? { resource_kind: resource.class.model_name.singular, resource_id: resource.id } : {}
      AdminAuditEvent.create!(**resource_attributes, actor_kind:, origin: @origin, action:, outcome:, admin_user: admin,
        correlation_id: @correlation, field_changes:)
    end
  end
end
