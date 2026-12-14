module CapsuleCryptography
  module NonceMaintenance
    def self.bootstrap
      KeyCustody.with_secrets { true }
      configuration = NonceConnection.new("migrate")
      configuration.open do |db|
        db.exec("BEGIN")
        db.exec("LOCK TABLE nonce_authority.control, nonce_authority.capsule_nonce_states IN ACCESS EXCLUSIVE MODE")
        if db.exec("SELECT 1 FROM nonce_authority.control UNION ALL SELECT 1 FROM nonce_authority.capsule_nonce_states LIMIT 1").ntuples.positive?
          raise NonceAuthority::Conflict
        end

        db.exec_params("INSERT INTO nonce_authority.control(authority_id, epoch, environment, custody_identity_check, write_state) VALUES ($1, $2, $3, $4, 'suspended')",
          [ configuration.authority_id, configuration.epoch, configuration.environment, NonceAuthority.custody_check ])
        db.exec("INSERT INTO nonce_authority.events(operation, level) VALUES ('authority_initialized', 'suspended')")
        db.exec("COMMIT")
      end
    end

    def self.initialize_key(uuid)
      parameters = KeyCustody.parameters!(uuid)
      reference = NonceAuthority::Reference.load(uuid, expected: JSON.parse(parameters.export_json))
      KeyCustody.recover(uuid) { true }
      configuration = NonceConnection.new("operator")
      configuration.open do |db|
        db.exec_params("SELECT nonce_authority.initialize_key($1, $2, $3, $4, $5, $6, $7, $8)",
          [ configuration.authority_id, configuration.epoch, configuration.environment, NonceAuthority.custody_check, *reference.arguments ]).getvalue(0, 0)
      end
    end

    def self.transition(target, next_epoch: nil, checkpoint: nil)
      configuration = NonceConnection.new("operator")
      configuration.open do |db|
        if target == "active"
          KeyCustody.with_secrets { true }
          reconcile_associations!(db)
          custody_check = NonceAuthority.custody_check
        end
        db.exec_params("SELECT nonce_authority.transition($1, $2, $3, $4, $5, $6, $7)",
          [ configuration.authority_id, configuration.epoch, configuration.environment, custody_check, target, next_epoch, checkpoint ]).getvalue(0, 0)
      end
    end

    def self.reconcile_associations!(db)
      rows = db.exec("SELECT capsule_uuid, encode(key_identity, 'hex') AS identity, crypto_version, key_generation " \
        "FROM nonce_authority.capsule_nonce_states")
      rows.each do |row|
        uuid = row.fetch("capsule_uuid")
        parameters = KeyCustody.parameters!(uuid)
        expected = JSON.parse(parameters.export_json)
        reference = NonceAuthority::Reference.load(uuid, expected:)
        unless reference.arguments == [ uuid, "\\x#{row.fetch('identity')}", Integer(row.fetch("crypto_version")), Integer(row.fetch("key_generation")) ]
          raise NonceAuthority::Conflict
        end
        KeyCustody.recover(uuid) { true }
      end
    end
    private_class_method :reconcile_associations!
  end
end
