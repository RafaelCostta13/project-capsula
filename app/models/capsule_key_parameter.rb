class CapsuleKeyParameter < ApplicationRecord
  class Unavailable < StandardError; end

  self.filter_attributes += %i[master_id salt]

  belongs_to :capsule

  def readonly?
    persisted? || super
  end

  validates :environment, inclusion: { in: CapsuleCryptography::Configuration::ENVIRONMENTS }
  validate do
    errors.add(:master_id, :invalid) unless CapsuleCryptography::Configuration.valid_master_id?(master_id)
    errors.add(:salt, :invalid) unless salt&.bytesize == 32
  end
  validates :crypto_version, :key_generation, inclusion: { in: [ 1 ] }

  def self.create_for!(capsule)
    config = CapsuleCryptography::Configuration.new
    attributes = { capsule_id: capsule.id, environment: config.environment, master_id: config.master_id,
      salt: SecureRandom.random_bytes(32), crypto_version: 1, key_generation: 1, created_at: Time.current }
    raise Unavailable unless new(**attributes, capsule:).valid?

    # Keep bound values out of SQL text and turn a collision into a safe failure.
    binds = attributes.map { |name, value| ActiveRecord::Relation::QueryAttribute.new(name.to_s, value, type_for_attribute(name.to_s)) }
    sql = <<~SQL
      INSERT INTO public.capsule_key_parameters (capsule_id, environment, master_id, salt, crypto_version, key_generation, created_at)
      VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT DO NOTHING RETURNING id
    SQL
    result = with_connection { |connection| connection.exec_query(sql, "Capsule parameters", binds, prepare: true) }
    raise Unavailable if result.empty?

    find(result.first.fetch("id"))
  rescue CapsuleCryptography::Configuration::Unavailable, ActiveRecord::ActiveRecordError, SystemCallError
    raise Unavailable, "Parâmetros criptográficos indisponíveis", cause: nil
  end

  def export_json
    JSON.generate(format_version: 1, environment:, master_id:, capsule_uuid: capsule_id,
      salt: salt.unpack1("H*"), crypto_version:, key_generation:)
  end
end
