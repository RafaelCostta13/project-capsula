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

      %w[lock_capsule_for_deposit capsule_has_deposit_commitments].each do |name|
        signature = "public.#{name}(uuid)"
        function = @connection.select_value("SELECT pg_get_functiondef(to_regprocedure('#{signature}'))")
        next unless function

        stream.puts "  execute <<~'SQL'"
        stream.puts function.rstrip.indent(4) + ";"
        stream.puts "    REVOKE ALL ON FUNCTION #{signature} FROM PUBLIC;"
        stream.puts "  SQL"
        stream.puts
      end
    end
  end
end
