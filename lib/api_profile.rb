module ApiProfile
  class Invalid < StandardError; end

  ROLES = { "public" => "capsule_public", "admin" => "capsule_admin" }.freeze

  def self.current
    ENV.fetch("API_PROFILE", "public")
  end

  def self.admin?
    current == "admin"
  end

  def self.validate_http!
    selected = ENV["API_PROFILE"]
    raise Invalid, "Defina API_PROFILE como public ou admin" unless ROLES.key?(selected)
    raise Invalid, "O perfil administrativo está restrito a DEV/test" if admin? && !Rails.env.development? && !Rails.env.test?
    raise Invalid, "Configuração de perfil e credencial incompatíveis" unless ENV["DB_USER"] == ROLES.fetch(selected)

    database_role!(ROLES.fetch(selected))
    if admin?
      Administration::Configuration.authentication.hmac_key
      Administration::Configuration.key
    end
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
