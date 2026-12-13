module Administration
  module Policy
    CAPSULE_TERMS = "capsule_terms_update"
    LIFECYCLE_ACTIONS = %w[publish suspend resume unpublish].freeze
    LIFECYCLE_PROOFS = LIFECYCLE_ACTIONS.map { |action| "capsule_#{action}" }.freeze
    CAPSULE_ACTIONS = [ *%w[identity capsules.read capsules.create capsules.update], CAPSULE_TERMS ].freeze
    PROOF_PURPOSES = [ *%w[password_change authenticator renew_codes], CAPSULE_TERMS, *LIFECYCLE_PROOFS ].freeze

    ACTIONS = {
      "identity_reader" => %w[identity],
      "security_operator" => %w[identity password_change authenticator renew_codes],
      "capsule_operator" => CAPSULE_ACTIONS,
      "capsule_publisher" => [ *CAPSULE_ACTIONS, "capsules.cover.manage",
        *LIFECYCLE_ACTIONS.map { |action| "capsules.#{action}" }, *LIFECYCLE_PROOFS ]
    }.freeze

    def self.permits?(admin, action)
      ApiProfile.admin? && admin.status == "enabled" && ACTIONS.fetch(admin.role, []).include?(action)
    end
  end
end
