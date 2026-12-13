class CreatePublicCapsuleCatalog < ActiveRecord::Migration[8.1]
  PRIOR_SCOPES = %w[
    user_identity user_ip registration_create_ip registration_resume_ip registration_resume_identity
    registration_change_ip registration_change_identity verification_issue_ip verification_issue_user
    verification_issue_contact verification_confirm_ip verification_confirm_user verification_confirm_contact
    recovery_ip recovery_identity recovery_contact recovery_request
  ].freeze
  CATALOG_SCOPES = %w[catalog_list_ip catalog_detail_ip catalog_cover_ip].freeze

  def up
    execute <<~SQL
      CREATE VIEW public.public_capsules WITH (security_barrier = true, security_invoker = false) AS
      SELECT capsule.id, capsule.name, left(capsule.description, 4096) AS description,
        capsule.price_cents, capsule.currency, capsule.opening_date, capsule.state,
        cover.id AS cover_id, cover.content_type AS cover_content_type, cover.byte_size AS cover_byte_size,
        cover.sha256 AS cover_sha256
      FROM public.capsules AS capsule
      INNER JOIN public.capsule_covers AS cover ON cover.id = capsule.cover_id AND cover.capsule_id = capsule.id
      WHERE capsule.state IN ('published', 'suspended') AND cover.status = 'attached'
    SQL
    replace_rate_scopes(PRIOR_SCOPES + CATALOG_SCOPES)
  end

  def down
    execute "DROP VIEW public.public_capsules"
    execute "DELETE FROM public.authentication_rate_limits WHERE scope IN (#{sql_values(CATALOG_SCOPES)})"
    replace_rate_scopes(PRIOR_SCOPES)
  end

  private

  def replace_rate_scopes(scopes)
    remove_check_constraint :authentication_rate_limits, name: "authentication_rate_limits_scope"
    add_check_constraint :authentication_rate_limits, "scope IN (#{sql_values(scopes)})", name: "authentication_rate_limits_scope"
  end

  def sql_values(values)
    values.map { |value| quote(value) }.join(", ")
  end
end
