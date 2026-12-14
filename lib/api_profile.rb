module ApiProfile
  class Invalid < StandardError; end

  ROLES = { "public" => "capsule_public", "admin" => "capsule_admin", "custody" => "capsule_custody" }.freeze

  def self.current
    ENV.fetch("API_PROFILE", "public")
  end

  def self.admin?
    current == "admin"
  end

  def self.custody?
    current == "custody"
  end

  def self.private_http?
    admin? || custody?
  end

  def self.validate_http!
    selected = ENV["API_PROFILE"]
    raise Invalid, "Defina API_PROFILE como public, admin ou custody" unless ROLES.key?(selected)
    raise Invalid, "O perfil administrativo está restrito a DEV/test" if private_http? && !Rails.env.local?
    raise Invalid, "Configuração de perfil e credencial incompatíveis" unless ENV["DB_USER"] == ROLES.fetch(selected)

    database_role!(ROLES.fetch(selected))
    Administration::Configuration.authentication.hmac_key if private_http?
    Administration::Configuration.key if admin?
  rescue Authentication::Configuration::Invalid
    raise Invalid, "Configuração de segurança administrativa inválida", cause: nil
  end

  def self.database_role!(expected)
    connection = ActiveRecord::Base.connection
    roles = connection.select_one("SELECT current_user AS active, session_user AS connected")
    return if roles.values_at("active", "connected") == [ expected, expected ]

    raise Invalid, "Credencial PostgreSQL incompatível com esta operação"
  end
end
