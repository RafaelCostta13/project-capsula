require Rails.root.join("lib/capsule/catalog_schema_dump")

ActiveSupport.on_load(:active_record_postgresqladapter) do
  require "active_record/connection_adapters/postgresql/schema_dumper"

  ActiveRecord::ConnectionAdapters::PostgreSQL::SchemaDumper.prepend(CapsuleApi::CatalogSchemaDump)
end
