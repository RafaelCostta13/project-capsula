# Privilégios PostgreSQL

O bootstrap DEV usa o superusuário somente para criar os papéis, preparar os bancos `capsule_development` e `capsule_test` e remover privilégios conflitantes. `capsule_migrate` é proprietário do banco e dos objetos da aplicação. A configuração revoga CONNECT/TEMP de PUBLIC nos bancos controlados, remove CREATE do schema `public` e concede USAGE apenas aos papéis listados. Os papéis operacionais têm LOGIN, sem SUPERUSER, CREATEDB, CREATEROLE, REPLICATION, BYPASSRLS, vínculo com outros papéis ou propriedade de objetos.

A lista abaixo é aplicada por `db:operational_grants` dentro de uma transação. Objetos de domínios futuros exigem regra explícita. [SQL de grants](../../db/operational-grants.sql) · [Privilégios do PostgreSQL](https://www.postgresql.org/docs/17/ddl-priv.html)

| Objeto | API pública | Worker público | API administrativa | Provisionamento |
| --- | --- | --- | --- | --- |
| `users`, `user_phones` | SELECT, INSERT, UPDATE | SELECT e UPDATE de `updated_at` para locks | — | — |
| `user_emails` | SELECT, INSERT, UPDATE, DELETE | SELECT e UPDATE de `updated_at` para locks | — | — |
| `user_sessions`, `registration_sessions` | SELECT, INSERT, UPDATE | SELECT, DELETE e UPDATE de `updated_at` para locks | — | — |
| `authentication_rate_limits` | SELECT, INSERT, UPDATE | SELECT, DELETE | — | — |
| `password_recovery_requests` | SELECT, INSERT, UPDATE | SELECT, DELETE e UPDATE de `revoked_at` para locks | — | — |
| `personal_recovery_codes`, `customer_mfa_recovery_codes` | SELECT, INSERT, UPDATE | SELECT, DELETE | — | — |
| `contact_verification_challenges`, `customer_mfa_contexts` | SELECT, INSERT, UPDATE | SELECT, UPDATE, DELETE | — | — |
| `customer_mfa_credentials` | SELECT, INSERT, UPDATE | — | — | — |
| `password_recovery_notifications`, `customer_mfa_notifications` | SELECT, INSERT | SELECT, UPDATE, DELETE | — | — |
| `admin_users` | — | — | SELECT e UPDATE dos campos de ativação e senha | SELECT, INSERT e UPDATE de desabilitação, senha e autorização inicial |
| `admin_sessions`, `admin_auth_contexts` | — | — | SELECT, INSERT, UPDATE | SELECT, DELETE e UPDATE de campos de revogação |
| `admin_mfa_credentials`, `admin_mfa_codes` | — | — | SELECT, INSERT, UPDATE | — |
| `admin_rate_limits` | — | — | SELECT, INSERT, UPDATE | SELECT, DELETE |
| `admin_audit_events` | — | — | INSERT e SELECT somente de `id` para RETURNING | INSERT e SELECT somente de `id` |
| `solid_queue_jobs`, `solid_queue_ready_executions`, `solid_queue_scheduled_executions` | SELECT, INSERT, UPDATE | SELECT, INSERT, UPDATE, DELETE | — | — |
| `solid_queue_failed_executions` | SELECT de `job_id` | SELECT, INSERT, UPDATE, DELETE | — | — |
| Demais tabelas `solid_queue_*` enumeradas no SQL | — | SELECT, INSERT, UPDATE, DELETE | — | — |
| `schema_migrations`, `ar_internal_metadata` | SELECT | SELECT | SELECT | — |
| `capsules` | — | — | SELECT e INSERT/UPDATE por coluna | — |
| `capsule_publications` | — | — | SELECT, INSERT | — |
| `capsule_covers` | — | — | SELECT e INSERT por coluna | — |
| `public_capsules` | SELECT | — | — | — |
| `deposits` | SELECT e INSERT/UPDATE por coluna | SELECT de `id` e `status` | — | — |
| `deposit_videos` | SELECT, DELETE, INSERT de colunas do upload e UPDATE de agendamento e recuperação | SELECT e UPDATE de estados e metadados de análise | — | — |
| `lock_capsule_for_deposit(uuid)` | EXECUTE | — | — | — |
| `capsule_has_deposit_commitments(uuid)` | — | — | EXECUTE | — |
| Tabelas futuras | — | — | — | — |

A API administrativa pode ler as colunas de `capsules`, inserir `created_by_admin_id`, `name`, `description`, `opening_date`, `price_cents`, `currency`, `lock_version`, `created_at` e `updated_at`, e atualizar `name`, `description`, `opening_date`, `price_cents`, `currency`, `lock_version`, `updated_at`, `state` e `cover_id`. UUID e estado vêm dos defaults do PostgreSQL. O Active Record inclui a versão inicial zero no INSERT. O papel operacional não recebe DELETE, TRUNCATE nem UPDATE do UUID, do autor ou do instante de criação. `field_changes` segue o grant de INSERT de auditoria e não é legível pelos papéis operacionais.

Concedemos USAGE somente às sequences das tabelas de fila nas quais cada papel pode inserir. As rotinas listadas na matriz recebem EXECUTE por papel e o padrão EXECUTE de PUBLIC está revogado para futuras rotinas do migrador. Os papéis usam as funções nativas permitidas em `pg_catalog`, como `gen_random_uuid()` e funções de catálogo. O bootstrap não altera privilégios de funções nativas. [Privilégios padrão no PostgreSQL](https://www.postgresql.org/docs/17/sql-alterdefaultprivileges.html)

O worker público usa seu próprio login e ciclo de manutenção. Ele não recebe chave TOTP administrativa, acesso às tabelas privadas ou credencial operacional. A API administrativa e o provisionamento não acessam Solid Queue. Se um RF futuro introduzir trabalho assíncrono administrativo, ele terá banco ou fila, processo e autoridade explícitos, com isolamento independente do nome da fila.

O serviço de publicação controla mutação de `state` e `cover_id` por operações explícitas, com sessão, permissões específicas, versão e auditoria. `capsule_publications` é inserida uma única vez e a API carece de UPDATE e DELETE. A FK composta protege a moeda da cápsula após publicação. Em `capsule_covers`, o papel insere o dono, as dimensões e os timestamps. A view pública expõe o UUID vigente, e a entrega ocorre fora do Rails. [Operação DEV](../operations/ADMINISTRATION_DEV.md)

O acesso do RF013 usa a view `public.public_capsules` pertencente a `capsule_migrate`, com barreira de segurança e verificação de privilégios nas tabelas pelo proprietário. A view é de leitura por construção e restringe estados e associação de capa na consulta. `capsule_public` não recebe SELECT nem escrita sobre `capsules`, `capsule_covers` ou `capsule_publications`. A cota do catálogo usa os grants existentes de `authentication_rate_limits` com escopos próprios. [ADR-012](../adr/ADR-012-projecao-do-catalogo-publico.md)

O papel público insere apenas titular, cápsula, título e timestamps em `deposits`, atualiza apenas título e `updated_at`, e carece de DELETE e TRUNCATE. O escopo por titular é aplicado na API. A rotina pública `lock_capsule_for_deposit` retorna a data da cápsula publicada e mantém um lock compartilhado até o fim da transação. A rotina administrativa `capsule_has_deposit_commitments` retorna apenas um booleano e permite preservar rascunhos sem dar à administração leitura dos depósitos. As duas funções têm proprietário `capsule_migrate`, `SECURITY DEFINER`, nomes de tabelas qualificados, caminho de busca fixo e EXECUTE restrito pela matriz.

O papel público troca a linha de `deposit_videos` com DELETE e INSERT no upload. Para agendamento e recuperação, pode atualizar apenas `status`, `validation_error_code`, `validation_job_id`, `validation_requested_at` e `updated_at` e consultar o identificador em execuções falhas da fila. O worker consulta `deposits.id` e `deposits.status` e atualiza apenas as colunas de resultado, tentativa e controle de job em `deposit_videos`. Os papéis administrativos e de provisionamento ficam fora desse acesso. [Operação DEV](../operations/STORAGE_DEV.md#vídeos-temporários-rf015)
