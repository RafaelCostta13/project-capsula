module CapsuleApi
  module CatalogSchemaDump
    private

    def tables(stream)
      super
      definition = @connection.select_value(<<~SQL)
        SELECT pg_get_viewdef(oid, true)
        FROM pg_class
        WHERE oid = to_regclass('public.public_capsules') AND relkind = 'v'
      SQL
      if definition
        stream.puts "  execute <<~SQL"
        stream.puts "    CREATE VIEW public.public_capsules WITH (security_barrier = true, security_invoker = false) AS"
        stream.puts definition.indent(4)
        stream.puts "  SQL"
        stream.puts
      end

      %w[lock_capsule_for_deposit(uuid) capsule_has_deposit_commitments(uuid) capsule_has_crypto_history(uuid)
        reject_capsule_identity_change()].each do |name|
        signature = "public.#{name}"
        function = @connection.select_value("SELECT pg_get_functiondef(to_regprocedure('#{signature}'))")
        next unless function

        stream.puts "  execute <<~'SQL'"
        stream.puts function.rstrip.indent(4) + ";"
        stream.puts "    REVOKE ALL ON FUNCTION #{signature} FROM PUBLIC;"
        stream.puts "  SQL"
        stream.puts
      end

      triggers = @connection.select_values(<<~SQL)
        SELECT pg_get_triggerdef(oid) FROM pg_trigger
        WHERE NOT tgisinternal AND (
          (tgrelid = to_regclass('public.capsules') AND tgname = 'protect_capsule_uuid') OR
          (tgrelid = to_regclass('public.capsule_key_parameters') AND tgname = 'protect_capsule_parameters') OR
          (tgrelid = to_regclass('public.capsule_operational_keys') AND tgname = 'protect_capsule_operational_keys') OR
          (tgrelid = to_regclass('public.capsule_key_custody_states') AND tgname = 'protect_capsule_custody_state')
        ) ORDER BY tgname
      SQL
      triggers.each { |trigger| stream.puts "  execute #{trigger.inspect}" }
      stream.puts if triggers.any?
      if @connection.table_exists?("encrypted_objects")
        stream.puts '  execute Rails.root.join("db/encrypted-object-constraints.sql").read'
        if @connection.table_exists?("encrypted_storage_controls")
          stream.puts '  execute Rails.root.join("db/encrypted-integrity-constraints.sql").read'
          stream.puts %q{  execute "INSERT INTO encrypted_storage_controls(id) VALUES ('primary'), ('secondary'), ('scheduler')"}
        end
        stream.puts
      end
    end
  end
end
