class SimplifyCapsuleThumbnails < ActiveRecord::Migration[8.1]
  def up
    execute "LOCK TABLE capsules, capsule_covers IN SHARE ROW EXCLUSIVE MODE"
    verify_import!
    execute "DROP VIEW public.public_capsules"
    execute <<~SQL
      CREATE VIEW public.public_capsules WITH (security_barrier = true, security_invoker = false) AS
      SELECT capsule.id, capsule.name, left(capsule.description, 4096) AS description,
        capsule.price_cents, capsule.currency, capsule.opening_date, capsule.state, cover.id AS cover_id
      FROM public.capsules AS capsule
      INNER JOIN public.capsule_covers AS cover ON cover.id = capsule.cover_id AND cover.capsule_id = capsule.id
      WHERE capsule.state IN ('published', 'suspended')
    SQL
    remove_check_constraint :capsule_covers, name: "capsule_cover_status"
    remove_check_constraint :capsule_covers, name: "capsule_cover_metadata"
    remove_index :capsule_covers, %i[status created_at]
    remove_columns :capsule_covers, :status, :storage, :content_type, :byte_size, :sha256, :stored_at
    add_check_constraint :capsule_covers, "width BETWEEN 1 AND 4096 AND height BETWEEN 1 AND 4096",
      name: "capsule_thumbnail_dimensions"
    scope = connection.check_constraints(:authentication_rate_limits).find do |item|
      item.name == "authentication_rate_limits_scope"
    end
    execute "DELETE FROM authentication_rate_limits WHERE scope = 'catalog_cover_ip'"
    remove_check_constraint :authentication_rate_limits, name: scope.name
    add_check_constraint :authentication_rate_limits,
      scope.expression.sub(", 'catalog_cover_ip'::character varying", ""), name: scope.name
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Restaure o banco e o bucket preservados antes do corte"
  end

  private

  def verify_import!
    condition = "cover.stored_at IS NOT NULL OR capsule.cover_id = cover.id"
    rows = select_all(<<~SQL)
      SELECT cover.id, cover.byte_size, cover.sha256,
             COALESCE(capsule.cover_id = cover.id AND capsule.state <> 'draft', false) AS publicly_visible
      FROM capsule_covers cover JOIN capsules capsule ON capsule.id = cover.capsule_id
      WHERE #{condition}
    SQL
    files = Administration::ThumbnailFiles.new
    rows.each do |row|
      id = row.fetch("id")
      bytes = files.read(id)
      if row.fetch("publicly_visible") && files.read(id, public: true) != bytes
        raise "Capa pública #{id} divergente; repita a importação"
      end
      unless bytes.bytesize == row.fetch("byte_size") && Digest::SHA256.hexdigest(bytes) == row.fetch("sha256")
        raise "Capa antiga #{id} ausente ou divergente. Execute thumbnails:import_legacy antes da migration."
      end
    rescue Administration::ThumbnailFiles::Unavailable
      raise "Capa antiga #{id} ausente. Execute thumbnails:import_legacy antes da migration."
    end
  end
end
