require "rails_helper"

RSpec.describe CapsuleCryptography::NoncePolicy do
  it "serializa inteiros sem truncar para 96 bits unsigned big-endian" do
    vectors = {
      1 => "000000000000000000000001", 255 => "0000000000000000000000ff",
      256 => "000000000000000000000100", 2**64 => "000000010000000000000000",
      2**96 - 1 => "ffffffffffffffffffffffff"
    }
    vectors.each do |number, hex|
      bytes = described_class.nonce(number)
      expect(bytes.bytesize).to eq(12)
      expect(bytes.unpack1("H*")).to eq(hex)
    end
    [ 0, -1, 2**96, 1.5, "1", nil ].each do |invalid|
      expect { described_class.nonce(invalid) }.to raise_error(ArgumentError)
    end
  end

  it "debita blocos de conteúdo, AAD v1 e comprimentos sem aritmética fracionária" do
    { 1 => 6, 15 => 6, 16 => 6, 17 => 7, 40_000_000 => 2_500_005, 2**30 => 67_108_869 }.each do |bytes, blocks|
      expect(described_class.blocks(bytes)).to eq(blocks)
    end
    [ 0, -1, 2**30 + 1, 1.0, "16", nil ].each do |invalid|
      expect { described_class.blocks(invalid) }.to raise_error(ArgumentError)
    end
  end
end
