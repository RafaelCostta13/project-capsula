module Administration
  module Policy
    CAPSULE_TERMS = "capsule_terms_update"
    LIFECYCLE_ACTIONS = %w[publish suspend resume unpublish].freeze
    LIFECYCLE_PROOFS = LIFECYCLE_ACTIONS.map { |action| "capsule_#{action}" }.freeze
    CAPSULE_CRYPTO_READ = "capsules.crypto_parameters.read"
    KEY_PROVISION_PROOF = "capsule_key_provision"
    KEY_PROVISION = "capsules.crypto_keys.provision"
    NONCE_STATUS = "capsules.crypto_nonce_status.read"
    STORAGE_INTEGRITY = "storage.integrity.read"
    KEY_STATUS = "capsules.crypto_keys.status.read"
    CAPSULE_ACTIONS = [ *%w[identity capsules.read capsules.create capsules.update], CAPSULE_TERMS, CAPSULE_CRYPTO_READ ].freeze
    PROOF_PURPOSES = [ *%w[password_change authenticator renew_codes], CAPSULE_TERMS, *LIFECYCLE_PROOFS, KEY_PROVISION_PROOF ].freeze

    ACTIONS = {
      "identity_reader" => %w[identity],
      "security_operator" => %w[identity password_change authenticator renew_codes],
      "capsule_operator" => CAPSULE_ACTIONS,
      "capsule_publisher" => [ *CAPSULE_ACTIONS, KEY_PROVISION, KEY_STATUS, NONCE_STATUS, STORAGE_INTEGRITY, "capsules.cover.manage",
        *LIFECYCLE_ACTIONS.map { |action| "capsules.#{action}" }, *LIFECYCLE_PROOFS ]
    }.freeze

    def self.permits?(admin, action)
      return false if ApiProfile.custody? && action != KEY_PROVISION

      permission = action == KEY_PROVISION_PROOF ? KEY_PROVISION : action
      ApiProfile.private_http? && admin.status == "enabled" && ACTIONS.fetch(admin.role, []).include?(permission)
    end
  end
end
