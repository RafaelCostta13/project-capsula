module CapsuleCryptography
  class EnvelopeVerification
    def self.authenticate(input, identity:, envelope_size:, sha256:)
      SyntheticExecution.validate!
      KeyCustody.recover(identity.capsule_id) do |material, parameters|
        unless [ identity.crypto_version, identity.key_generation ] == [ parameters.crypto_version, parameters.key_generation ]
          raise EnvelopeV1::Failure, "envelope_identity_mismatch"
        end

        material.with_bytes { |key| EnvelopeV1.authenticate(input, identity:, key:, envelope_size:, sha256:) }
      end
    rescue EnvelopeV1::Failure, KeyCustody::Unavailable, IOError, SystemCallError
      Rails.logger.warn("rf022_envelope_verification_failed")
      raise EnvelopeV1::Failure, "envelope_verification_failed", cause: nil
    end
  end
end
