module CapsuleCryptography
  module SyntheticExecution
    class Unauthorized < StandardError; end

    PROFILE = "worker-crypto"
    ROLE = "capsule_crypto"
    MASTER_ID = "rf022-synthetic-v1"

    def self.validate!
      unless Rails.env.local? && ApiProfile.current == PROFILE && ENV["RF022_SYNTHETIC_EXECUTION"] == "true"
        raise Unauthorized, "Execução sintética indisponível"
      end

      ApiProfile.database_role!(ROLE)
    end
  end
end
