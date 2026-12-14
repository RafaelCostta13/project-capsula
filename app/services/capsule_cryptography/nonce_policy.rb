module CapsuleCryptography
  module NoncePolicy
    VERSION = 1
    MAX_OPERATIONS = 2**26
    MAX_BLOCKS = 2**45
    MAX_PLAINTEXT_BYTES = 2**30
    MAX_NONCE = 2**96 - 1
    AAD_BYTES = 55
    BLOCK_BYTES = 16

    def self.blocks(bytes)
      unless bytes.is_a?(Integer) && bytes.between?(1, MAX_PLAINTEXT_BYTES)
        raise ArgumentError, "Tamanho de plaintext inválido"
      end

      (bytes + BLOCK_BYTES - 1) / BLOCK_BYTES + (AAD_BYTES + BLOCK_BYTES - 1) / BLOCK_BYTES + 1
    end

    def self.nonce(counter)
      unless counter.is_a?(Integer) && counter.between?(1, MAX_NONCE)
        raise ArgumentError, "Contador de nonce inválido"
      end

      [ counter >> 64, counter & (2**64 - 1) ].pack("NQ>")
    end
  end
end
