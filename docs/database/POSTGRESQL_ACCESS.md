# Privilégios PostgreSQL

O bootstrap DEV usa o superusuário somente para criar os papéis, preparar os bancos `capsule_development` e `capsule_test` e remover privilégios conflitantes. `capsule_migrate` é proprietário do banco e dos objetos da aplicação. A configuração revoga CONNECT/TEMP de PUBLIC nos bancos controlados, remove CREATE do schema `public` e concede USAGE apenas aos papéis listados. Os papéis operacionais habilitados têm LOGIN, sem SUPERUSER, CREATEDB, CREATEROLE, REPLICATION, BYPASSRLS, vínculo com outros papéis ou propriedade de objetos.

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
| `capsule_key_parameters` | — | — | SELECT e INSERT por coluna | — |
| `capsule_publications` | — | — | SELECT, INSERT | — |
| `capsule_covers` | — | — | SELECT e INSERT por coluna | — |
| `public_capsules` | SELECT | — | — | — |
| `deposits` | SELECT e INSERT/UPDATE por coluna | SELECT de `id`, `status` e `capsule_id` | — | — |
| `deposit_videos` | SELECT, DELETE, INSERT de colunas do upload e UPDATE de agendamento e recuperação | SELECT e UPDATE de estados, análise e classificação | — | — |
| `deposit_video_processings` | SELECT, DELETE para substituição, INSERT e UPDATE de campos de solicitação e operação | SELECT e UPDATE de estado, tentativa, códigos e resultado | — | — |
| `lock_capsule_for_deposit(uuid)` | EXECUTE | EXECUTE | — | — |
| `capsule_has_deposit_commitments(uuid)` | — | — | EXECUTE | — |
| Tabelas futuras | — | — | — | — |

A API administrativa pode ler as colunas de `capsules`, inserir `created_by_admin_id`, `name`, `description`, `opening_date`, `price_cents`, `currency`, `lock_version`, `created_at` e `updated_at`, e atualizar `name`, `description`, `opening_date`, `price_cents`, `currency`, `lock_version`, `updated_at`, `state` e `cover_id`. UUID e estado vêm dos defaults do PostgreSQL. O Active Record inclui a versão inicial zero no INSERT. O papel operacional não recebe DELETE, TRUNCATE nem UPDATE do UUID, do autor ou do instante de criação. `field_changes` segue o grant de INSERT de auditoria e não é legível pelos papéis operacionais.

Em `capsule_key_parameters`, `capsule_admin` lê o registro e insere `capsule_id`, `environment`, `master_id`, `salt`, `crypto_version`, `key_generation` e `created_at`. O UUID próprio usa o default do PostgreSQL. O papel `capsule_custody` recebe leitura dos parâmetros. Os outros papéis operacionais ficam fora da tabela. O gatilho de imutabilidade rejeita as escritas destrutivas mesmo quando há privilégio de tabela. `capsule_migrate` é a autoridade estrutural. Somente `capsule_admin` recebe EXECUTE operacional de `capsule_has_crypto_history(uuid)`, que avalia o histórico no mesmo banco por `SECURITY DEFINER` com schema qualificado e caminho de busca fixo.

Concedemos USAGE somente às sequences das tabelas de fila nas quais cada papel pode inserir. As rotinas listadas na matriz recebem EXECUTE por papel e o padrão EXECUTE de PUBLIC está revogado para futuras rotinas do migrador. Os papéis usam as funções nativas permitidas em `pg_catalog`, como `gen_random_uuid()` e funções de catálogo. O bootstrap não altera privilégios de funções nativas. [Privilégios padrão no PostgreSQL](https://www.postgresql.org/docs/17/sql-alterdefaultprivileges.html)

O worker público usa seu próprio login e ciclo de manutenção. Ele não recebe chave TOTP administrativa, acesso às tabelas privadas ou credencial operacional. A API administrativa e o provisionamento não acessam Solid Queue. Se um RF futuro introduzir trabalho assíncrono administrativo, ele terá banco ou fila, processo e autoridade explícitos, com isolamento independente do nome da fila.

O serviço de publicação controla mutação de `state` e `cover_id` por operações explícitas, com sessão, permissões específicas, versão e auditoria. `capsule_publications` é inserida uma única vez e a API carece de UPDATE e DELETE. A FK composta protege a moeda da cápsula após publicação. Em `capsule_covers`, o papel insere o dono, as dimensões e os timestamps. A view pública expõe o UUID vigente, e a entrega ocorre fora do Rails. [Operação DEV](../operations/ADMINISTRATION_DEV.md)

O acesso do RF013 usa a view `public.public_capsules` pertencente a `capsule_migrate`, com barreira de segurança e verificação de privilégios nas tabelas pelo proprietário. A view é de leitura por construção e restringe estados e associação de capa na consulta. `capsule_public` não recebe SELECT nem escrita sobre `capsules`, `capsule_covers` ou `capsule_publications`. A cota do catálogo usa os grants existentes de `authentication_rate_limits` com escopos próprios. [ADR-012](../adr/ADR-012-projecao-do-catalogo-publico.md)

O papel público insere apenas titular, cápsula, título e timestamps em `deposits`, atualiza apenas título e `updated_at`, e carece de DELETE e TRUNCATE. O escopo por titular é aplicado na API. A rotina pública `lock_capsule_for_deposit` retorna a data da cápsula publicada e mantém um lock compartilhado até o fim da transação. A rotina administrativa `capsule_has_deposit_commitments` retorna apenas um booleano e permite preservar rascunhos sem dar à administração leitura dos depósitos. As duas funções têm proprietário `capsule_migrate`, `SECURITY DEFINER`, nomes de tabelas qualificados, caminho de busca fixo e EXECUTE restrito pela matriz.

O papel público troca a linha de `deposit_videos` com DELETE e INSERT no upload. Para agendamento e recuperação, pode atualizar apenas `status`, `validation_error_code`, `validation_job_id`, `validation_requested_at` e `updated_at` e consultar o identificador em execuções falhas da fila. O worker consulta `deposits.id`, `deposits.status` e `deposits.capsule_id`, executa a guarda de elegibilidade da cápsula e atualiza apenas as colunas de classificação, resultado, tentativa e controle de job em `deposit_videos`. Os papéis administrativos e de provisionamento ficam fora desse acesso. [Operação DEV](../operations/STORAGE_DEV.md#vídeos-temporários-rf015)

Em `deposit_video_processings`, o papel público cria ciclos e cancela ou recupera execuções. Os campos de resultado aceitam escrita apenas do worker. O worker não tem INSERT ou DELETE nessa tabela. Identificadores, vínculo, perfil e data de criação são permanentes. `partial_inserts` permite que o INSERT operacional emita somente as colunas autorizadas. [Grants](../../db/operational-grants.sql)

## Aprovação e descarte RF018

| Papel | Identidade do conteúdo | Aprovação | Descarte |
| --- | --- | --- | --- |
| `capsule_public` | Lê os hashes e a versão do resultado | SELECT, INSERT e DELETE | UPDATE de `original_storage_status`, `original_discarded_at` e `updated_at` no vídeo |
| `capsule_worker` | Persiste `content_sha256`, `output_sha256` e `output_version_id` durante a confirmação | Sem acesso | Leitura da disponibilidade do original para rejeitar novos trabalhos inelegíveis |
| `capsule_admin`, `capsule_provision` | Sem acesso | Sem acesso | Sem acesso |
| `capsule_migrate` | Autoridade de schema | Autoridade de schema | Autoridade de schema |

As permissões de UPDATE dos fluxos RF015 a RF017 continuam limitadas às colunas operacionais. A substituição apaga a aprovação antes de excluir o vídeo ou seu processamento, dentro da mesma transação. [Matriz executável](../../tests/administration/verify_roles.rb)

## Custódia RF020

| Papel | Autoridade |
| --- | --- |
| `capsule_custody` | Lê o UUID de cápsulas, os parâmetros e as chaves encapsuladas. Insere as colunas operacionais da chave e lê o marcador de continuidade. |
| `capsule_admin` | Lê exclusivamente `capsule_key_parameter_id` e `created_at` na tabela de chaves para projetar o estado. Emite provas vinculadas à cápsula. |
| `capsule_public`, `capsule_worker`, `capsule_provision` | Fora dos grants das tabelas de custódia. |
| `capsule_migrate` | Proprietário estrutural. Inicializa explicitamente o marcador de continuidade. |

A custódia lê as contas e sessões administrativas para autenticar e manter
o idle timeout. Escreve `admin_users.updated_at` para habilitar o lock de
coordenação e `admin_sessions.last_seen_at` e `updated_at` para manter a
sessão. Lê o vínculo e estado de revogação da credencial MFA, as colunas
necessárias para a prova sensível e atualiza seu `consumed_at`. Insere
auditoria com RETURNING de `id`. Fica fora dos digests de recuperação,
ciphertexts TOTP e tabelas de clientes, depósitos, mídia ou filas.
Os papéis de execução carecem de UPDATE, DELETE e TRUNCATE nas tabelas
de custódia. [Grants](../../db/operational-grants.sql) · [Ensaio de ACL](../../tests/administration/verify_custody_roles.rb)

## Autoridade de nonces RF021

A instância dedicada tem quatro logins independentes.

| Papel | Acesso |
| --- | --- |
| `capsule_nonce_migrate` | Propriedade estrutural, migrations e bootstrap explícito da autoridade. |
| `capsule_nonce_operator` | Inicialização de sequência e transição da autoridade por funções. Leitura das colunas de identidade e associação para reconciliação. |
| `capsule_nonce_reserve` | EXECUTE exclusivamente na função atômica de reserva. |
| `capsule_nonce_read` | EXECUTE exclusivamente na função de consulta de capacidade. |

Funções de entrada usam `SECURITY DEFINER`, objetos qualificados e
`search_path` restrito. EXECUTE de PUBLIC e escrita direta operacional são
revogados. A API administrativa recebe apenas a credencial de consulta.
API pública, workers de mídia e provisionamento de identidades ficam sem
rede e sem credencial de reserva. [SQL](../../db/nonce-authority-v1.sql)

## Execução sintética RF022

`capsule_crypto` é um login independente, habilitado no bootstrap
apenas com `CRYPTO_DB_PASSWORD`. A migração estrutural habitual reaplica
`db/operational-grants.sql` para conceder leitura da associação histórica,
da chave encapsulada e do estado de custódia, da projeção de cápsula e
depósito e dos metadados de vídeo e aprovação. O login não escreve em
custódia, depósitos ou filas e não lê dados administrativos nem títulos
de depósitos. A conexão PostgreSQL separada usa `capsule_nonce_reserve`,
com permissão para chamar a função de reserva RF021 e sem alteração
direta dos contadores. [Operação DEV](../operations/CRYPTO_WORKER_DEV.md)

## Preservação RF023

`capsule_crypto` registra envelopes e réplicas, altera as colunas operacionais da réplica primária por RLS e insere candidatos primários. O conjunto de grants Solid Queue para esse papel permite produzir jobs nas tabelas de jobs e execuções prontas/agendadas. A transição final exige colunas reservadas ao papel de replicação.

`capsule_storage` consulta o catálogo, altera somente colunas operacionais e cria candidatos secundários por RLS. Lê atributos de elegibilidade do depósito, identificadores e versões dos parâmetros sintéticos e metadados RF018. Executa as funções restritas de lock da cápsula e revisão. Os grants da Solid Queue habilitam consumo, recuperação e agendamento. As políticas de linha restringem a criação e a consulta de jobs e execuções à fila `encrypted_replication` para os papéis RF023. Registros de heartbeat dos processos Solid Queue são compartilhados. Os papéis operacionais têm restrições de DDL, exclusão do catálogo e acesso a identidades, digests esperados e locais imutáveis. A migração e a preparação S3 são operações separadas. [Grants](../../db/operational-grants.sql)

### Integridade e reparo em DEV e TEST

`capsule_integrity` lê o catálogo RF023, mantém as colunas operacionais de saúde e incidente e insere candidatos quando existe lease corretiva. O grant de coluna na PK do envelope permite lock. O trigger imutável impede alterações de identidade. RLS separa `encrypted_integrity` e `encrypted_integrity_schedule` da fila de replicação e das demais filas. O papel fica sem acesso à custódia, ao vídeo em plaintext e à rede PostgreSQL de nonces. A administração recebe SELECT somente sobre as tabelas de projeção administrativa deste RF. [Operação](../operations/ENCRYPTED_INTEGRITY_DEV.md)
