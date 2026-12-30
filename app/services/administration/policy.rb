module Administration
  module Policy
    CAPSULE_CREATE = "capsule_create"
    CAPSULE_UPDATE = "capsule_update"
    COVER_REPLACE = "capsule_cover_replace"
    COVER_REMOVE = "capsule_cover_remove"
    PARAMETERS_BACKFILL = "capsule_params_backfill"
    LIFECYCLE_ACTIONS = %w[publish suspend resume unpublish].freeze
    LIFECYCLE_PROOFS = LIFECYCLE_ACTIONS.map { |action| "capsule_#{action}" }.freeze
    CAPSULE_CRYPTO_READ = "capsules.crypto_parameters.read"
    KEY_PROVISION_PROOF = "capsule_key_provision"
    KEY_PROVISION = "capsules.crypto_keys.provision"
    NONCE_STATUS = "capsules.crypto_nonce_status.read"
    STORAGE_INTEGRITY = "storage.integrity.read"
    KEY_STATUS = "capsules.crypto_keys.status.read"
    CAPSULE_ACTIONS = %w[identity capsules.read capsules.create capsules.update].push(CAPSULE_CRYPTO_READ).freeze
    RESOURCE_PROOFS = [ CAPSULE_UPDATE, COVER_REPLACE, COVER_REMOVE, PARAMETERS_BACKFILL, *LIFECYCLE_PROOFS, KEY_PROVISION_PROOF ].freeze
    PROOF_PURPOSES = [ *%w[password_change authenticator renew_codes], CAPSULE_CREATE, *RESOURCE_PROOFS ].freeze
    PROOF_PERMISSIONS = {
      CAPSULE_CREATE => "capsules.create",
      CAPSULE_UPDATE => "capsules.update",
      COVER_REPLACE => "capsules.cover.manage",
      COVER_REMOVE => "capsules.cover.manage",
      PARAMETERS_BACKFILL => "capsules.create",
      KEY_PROVISION_PROOF => KEY_PROVISION,
      **LIFECYCLE_ACTIONS.to_h { |action| [ "capsule_#{action}", "capsules.#{action}" ] }
    }.freeze

    ACTIONS = {
      "identity_reader" => %w[identity],
      "security_operator" => %w[identity password_change authenticator renew_codes],
      "capsule_operator" => CAPSULE_ACTIONS,
      "capsule_publisher" => [ *CAPSULE_ACTIONS, KEY_PROVISION, KEY_STATUS, NONCE_STATUS, STORAGE_INTEGRITY, "capsules.cover.manage",
        *LIFECYCLE_ACTIONS.map { |action| "capsules.#{action}" } ]
    }.freeze

    def self.permits?(admin, action)
      return false if ApiProfile.custody? && action != KEY_PROVISION

      permission = PROOF_PERMISSIONS.fetch(action, action)
      ApiProfile.private_http? && admin.status == "enabled" && ACTIONS.fetch(admin.role, []).include?(permission)
    end
  end
end
