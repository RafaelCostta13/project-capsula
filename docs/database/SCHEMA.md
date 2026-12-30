# Schema PostgreSQL

O [schema versionado](../../db/schema.rb) registra tipos, defaults, nulabilidade, PK, FK e índices efetivos. A [migration inicial](../../db/migrate/20261210000000_create_solid_queue_tables.rb) reproduz o schema de instalação do Solid Queue 1.7.2. As tabelas abaixo pertencem à infraestrutura Rails e Solid Queue.

## Tabelas técnicas

| Tabela | Finalidade |
| --- | --- |
| `schema_migrations` | Registra versões aplicadas pelo Rails, com versão como chave primária. |
| `ar_internal_metadata` | Registra metadados como o ambiente Rails, com chave textual. |
| `solid_queue_jobs` | Guarda definição, estado temporal e argumentos de cada job. |
| `solid_queue_ready_executions`, `solid_queue_scheduled_executions` | Trabalhos disponíveis e agendados, indexados para seleção por prioridade, fila ou prazo. |
| `solid_queue_claimed_executions`, `solid_queue_failed_executions`, `solid_queue_blocked_executions` | Trabalhos assumidos, falhos e bloqueados por concorrência. |
| `solid_queue_processes` | Guarda registro de processos e heartbeat indexado. |
| `solid_queue_pauses`, `solid_queue_semaphores` | Pausa por fila e controle de concorrência, com unicidade das respectivas chaves. |
| `solid_queue_recurring_tasks`, `solid_queue_recurring_executions` | Definições recorrentes com chave única e registro por chave/horário únicos. |
| `solid_queue_batches`, `solid_queue_batch_executions` | Metadados de lotes e associação de jobs a lotes. |

As tabelas da fila têm PK bigint. As tabelas de execução referenciam o job por `job_id` obrigatório e único na respectiva tabela, com exclusão em cascata. `solid_queue_batch_executions.batch_id` também referencia o lote com exclusão em cascata. As referências de processo, supervisão e o `batch_id` em `solid_queue_jobs` têm índices conforme o schema e são mantidas pelo Solid Queue. Campos de argumentos e falhas podem conter dados de execução e devem ficar restritos a operadores autorizados.

## Tabelas de domínio do RF004

O bloco comum aplica-se às cinco tabelas. `id` é PK `uuid NOT NULL` com default `gen_random_uuid()`. O CHECK `<tabela>_id_uuid_v4` exige versão 4 da variante RFC. `created_at` e `updated_at` são `timestamp(6) without time zone NOT NULL`. Active Record grava esses instantes em UTC. As colunas específicas com default têm o valor indicado no catálogo.

### users

Identidade permanente do cliente. Nome e declaração de maioridade são dados pessoais.

| Campo específico | Tipo | Nullable |
| --- | --- | --- |
| `name` | `varchar(150)` | Não |
| `adult_declared_at` | `timestamp(6) without time zone` | Sim |

`users_name_nonblank` exige ao menos um caractere fora da classe de espaço do PostgreSQL. Um usuário pode ter zero ou mais e-mails e zero ou um telefone. O modelo permite um registro estrutural antes da conclusão do cadastro. A declaração temporal informa o registro de uma declaração, com comprovação de idade e aceites a cargo dos fluxos futuros.

### user_emails

Reserva de contato de e-mail do cliente. O endereço e a verificação são dados pessoais.

| Campo específico | Tipo | Nullable |
| --- | --- | --- |
| `user_id` | `uuid` | Não |
| `email` | `varchar(254)` | Não |
| `verified_at` | `timestamp(6) without time zone` | Sim |

`user_id` referencia `users.id` com `ON DELETE RESTRICT`. `index_user_emails_on_user_id` atende à busca dos contatos do usuário. `index_user_emails_on_email` protege busca e reserva única global. `user_emails_email_format` exige o perfil ASCII canônico em minúsculas, com parte local dot-atom de até 64 bytes e domínio pontuado. O mínimo e máximo comerciais de e-mails verificados dependem do fluxo transacional de cadastro e gestão de contatos.

### user_phones

Contato WhatsApp corrente. Número e verificação são dados pessoais.

| Campo específico | Tipo | Nullable |
| --- | --- | --- |
| `user_id` | `uuid` | Não |
| `phone_number` | `varchar(16)` | Não |
| `verified_at` | `timestamp(6) without time zone` | Sim |

`user_id` referencia `users.id` com `ON DELETE RESTRICT`. `index_user_phones_on_user_id` garante até um telefone por usuário e indexa a FK. `user_phones_e164_format` exige prefixo `+` e 2 a 15 dígitos, iniciados por dígito diferente de zero. O formato é compatível estruturalmente com E.164, com existência, verificação e titularidade dependentes de fluxos próprios. O mesmo número pode existir em usuários distintos nessa fundação.

### admin_users

Identidade administrativa independente. Nome e endereço de e-mail são dados pessoais administrativos.

| Campo específico | Tipo | Nullable |
| --- | --- | --- |
| `name` | `varchar(150)` | Não |
| `email` | `varchar(254)` | Não |

`admin_users_name_nonblank` exige nome com conteúdo. `admin_users_email_format` aplica o mesmo perfil de e-mail de clientes. `index_admin_users_on_email` garante unicidade e busca dentro do domínio administrativo. O mesmo endereço pode existir em um cliente e em um administrador. Um administrador pode ser responsável por zero ou mais cápsulas.

### capsules

Identidade da cápsula coletiva e vínculo com seu criador.

| Campo específico | Tipo | Nullable |
| --- | --- | --- |
| `created_by_admin_id` | `uuid` | Não |
| `name` | `varchar(150)` | Não |
| `description` | `text` | Sim |
| `opening_date` | `date` | Sim |
| `price_cents` | `bigint` | Sim |
| `currency` | `varchar(3)` | Sim |
| `state` | `varchar`, default `draft` | Não |
| `lock_version` | `bigint`, default `0` | Não |

`created_by_admin_id` referencia `admin_users.id` com `ON DELETE RESTRICT`. `index_capsules_on_created_by_admin_id` atende à associação. `capsules_name_nonblank` exige nome com conteúdo. `capsules_description_plain_text` rejeita início de tags, declarações ou instruções HTML em descrições. O campo deve ser apresentado como texto com escape em consumidores futuros. `opening_date` representa uma data civil independente de horário. A aplicação valida datas fornecidas segundo o calendário de America/Sao_Paulo. Os índices `(opening_date, id)` e `(created_at, id)` dão suporte ao filtro e à ordenação.

Os CHECKs `capsules_price_cents_valid` e `capsules_currency_brl` exigem preço positivo com moeda quando há preço e restringem a moeda a BRL quando preenchida. O RF012 substitui `capsules_draft` por `capsules_publication_state`. `capsules_lock_version_nonnegative` restringe a versão a inteiros não negativos. Active Record incrementa e compara a versão ao efetivar edições. O papel da API administrativa só pode atualizar colunas cadastrais e os campos técnicos da edição. [Matriz](POSTGRESQL_ACCESS.md)

## Política comum de contatos e exclusão

Os models `UserEmail` e `AdminUser` removem espaços nas extremidades e aplicam minúsculas ASCII na escrita e nas consultas por atributo. Pontos e sufixos com `+` permanecem. O perfil aceita parte local ASCII de forma dot-atom e domínio ASCII com rótulos DNS pontuados. Suporte a e-mail internacionalizado, nomes de domínio Unicode e formas entre aspas exige avaliação própria. Em SQL direto, forneça a forma canônica. O índice único arbitrará reservas concorrentes mesmo quando a validação Active Record for contornada.

Os models tratam UUIDs persistidos como somente leitura. O banco valida formato, PK, unicidade e dependências com foreign keys restritivas. SQL privilegiado pode alterar identificadores sem referências e está fora da política de mutação do Active Record. As restrições preservam dependências e complementam as políticas futuras de retenção, autorização e isolamento administrativo.

## Fundação de autenticação do RF005

`users.password_digest` e `admin_users.password_digest` são `varchar(60)` opcionais, com default nulo. Os CHECKs `users_password_digest_bcrypt` e `admin_users_password_digest_bcrypt` aceitam somente a representação BCrypt quando preenchida. A migração preserva as contas existentes e deixa suas credenciais ausentes.

As três novas tabelas possuem `id uuid NOT NULL DEFAULT gen_random_uuid()` como PK e CHECK de versão/variante UUID v4. `created_at` e `updated_at` são timestamps Rails `NOT NULL` em UTC sem default de banco. Os campos temporais abaixo usam o mesmo tipo. Campos opcionais têm default nulo.

### user_sessions e admin_sessions

| Campo | Tipo | Nulo | Finalidade |
| --- | --- | --- | --- |
| `user_id` ou `admin_user_id` | UUID | Não | FK para o titular do domínio, com `ON DELETE RESTRICT`. |
| `token_digest` | varchar(64) | Não | SHA-256 do segredo de sessão. Índice único em cada tabela. |
| `csrf_token_digest` | varchar(64) | Não | SHA-256 do segredo CSRF da sessão. |
| `authenticated_at`, `last_seen_at`, `expires_at` | timestamp(6) | Não | Emissão, atividade amostrada e expiração absoluta. |
| `revoked_at` | timestamp(6) | Sim | Registro persistente de revogação. |
| `mfa_verified_at` em admin_sessions | timestamp(6) | Não | Pré-condição estrutural administrativa futura. |

Os digests são 64 hexadecimais minúsculos distintos. Os CHECKs temporais exigem `authenticated_at <= last_seen_at < expires_at` e eventual revogação a partir da autenticação. Para sessões administrativas, MFA deve estar entre autenticação e última atividade. Há índices por FK, expiração absoluta e revogação, este último parcial. O código público emite e consulta exclusivamente `user_sessions`. `admin_sessions` prepara persistência, com o fluxo seguro de MFA a cargo de outro RF.

Uma sessão pública só é encontrada quando válida nos três critérios, expiração absoluta, inatividade e revogação. O update de atividade é condicional e mantém o término absoluto. A manutenção Solid Queue remove sessões após a retenção por revogação ou expiração absoluta, com até 500 registros por tabela por execução. O banco guarda exclusivamente digests de sessão e CSRF.

### authentication_rate_limits

| Campo | Tipo | Nulo | Finalidade |
| --- | --- | --- | --- |
| `scope` | varchar(24) | Não | `user_identity` ou `user_ip`. |
| `subject_digest` | varchar(64) | Não | HMAC-SHA256 com 64 hexadecimais minúsculos. |
| `window_started_at`, `window_ends_at` | timestamp(6) | Não | Janela fixa, com término estritamente posterior ao início. |
| `attempts_count` | integer | Não | Contador não negativo com default zero. |

O índice único `index_auth_limits_on_bucket` cobre `scope, subject_digest, window_started_at`. Transações e locks de linha controlam as reservas concorrentes. O índice de `window_ends_at` atende à remoção dos contadores após o prazo de retenção. A tabela não armazena endereços de contato nem IPs brutos.

## Cadastro de clientes do RF006

### users

| Coluna | Finalidade |
| --- | --- |
| `registration_status` | `incomplete` por padrão para registros existentes, `pending_verification` para cadastros criados pela API e `contacts_verified` ao concluir a verificação. |
| `registration_started_at` | Horário do servidor, obrigatório em `pending_verification`. |
| `registration_completed_at` | Nulo durante o cadastro pendente. O RF007 grava o horário do servidor ao concluir a verificação de todos os contatos. |
| `registration_version` | Contador inteiro de 64 bits, não negativo, iniciado em zero e incrementado na correção de contatos. |

Os limites de 2 a 5 e-mails distintos e um WhatsApp se aplicam por transação ao fluxo de cadastro. As constraints de unicidade do e-mail canônico e de um telefone por usuário continuam válidas para todas as operações. A migration mantém IDs, contatos e sessões normais existentes.

### registration_sessions

Segue o formato temporal e de digests de `user_sessions`, com credenciais separadas. Possui UUID v4, FK restritiva para `users`, índice único de digest do token e índices de usuário e expiração. O prazo absoluto é de 24 horas, com inatividade máxima de 60 minutos. Correções revogam as sessões restritas do titular e emitem uma nova sessão dentro da mesma transação. O job existente remove sessões restritas expiradas ou revogadas.

### authentication_rate_limits

A coluna `scope` passa a aceitar 32 caracteres e inclui cinco escopos do cadastro. O rollback remove apenas os contadores desses escopos antes de restaurar o limite anterior de 24 caracteres.

## Verificação de contatos do RF007

### contact_verification_challenges

| Campos | Finalidade e regras |
| --- | --- |
| `id`, `user_id` | UUID v4 primário e titular obrigatório com FK restritiva. |
| `user_email_id`, `user_phone_id`, `channel` | Uma única referência de contato conforme o canal. Duas FKs compostas garantem que o contato pertença ao titular. Remover o contato exclui somente seus desafios. |
| `purpose`, `contact_version` | Finalidade obrigatória `registration`. E-mails são substituídos por identidade de contato. Telefones mantêm o UUID e incrementam a versão. |
| `code_digest`, `delivery_payload` | HMAC-SHA256 hexadecimal de 64 caracteres e carga temporária cifrada, respectivamente. A carga é nula depois de entrega, revogação, consumo ou limpeza após expiração. |
| `issued_at`, `expires_at`, `delivered_at`, `consumed_at`, `revoked_at` | Emissão e expiração obrigatórias, com eventos opcionais e restrições cronológicas. Consumo pressupõe entrega e exclui revogação. |
| `attempts_count`, `max_attempts` | Contagem de tentativas iniciada em zero e limitada pelo orçamento de 1 a 10 persistido por desafio. |

Índices por titular, expiração e contato/emissão apoiam leitura e manutenção. Índices únicos parciais permitem um desafio sem consumo ou revogação por contato. A emissão revoga inclusive o desafio anterior já expirado. `user_phones.verification_version` é um inteiro de 64 bits, não negativo, iniciado em zero. Os índices compostos únicos em `user_emails` e `user_phones` dão suporte às FKs compostas. A tabela `authentication_rate_limits` ganha seis escopos `verification_*`.

`contacts_verified` exige data de conclusão e credencial no schema. A transação no serviço garante as condições entre tabelas e atualiza o contato e a conta na mesma fronteira de commit. A fila compartilha o banco para que a emissão e seu enqueue sejam atômicos. [Segurança](../security/CONTACT_VERIFICATION.md)

## Recuperação de senha do RF008

| Tabela | Finalidade e integridade |
| --- | --- |
| `password_recovery_requests` | UUID v4, tipo `password_reset` ou `recovery_code`, validade absoluta e estado por datas de revogação e conclusão. A conclusão registra o método. A abertura pública usa HMAC do e-mail e digests únicos de sessão e CSRF. O titular e o e-mail inicial são opcionais até a vinculação, depois protegidos por FK composta. O contexto de emissão pessoal exige titular, contato e identidade da sessão de origem. A autorização revalida a tabela da sessão conforme o seu tipo. |
| `personal_recovery_codes` | UUID v4 e FK restritiva para o cliente. Guarda SHA-256 do código de 256 bits. Índice parcial único por titular enquanto vigente. Consumo e revogação são mutuamente exclusivos. |
| `password_recovery_notifications` | Intenção de comunicação após redefinição. FKs compostas exigem o mesmo usuário da solicitação e do e-mail. Cada solicitação gera no máximo uma intenção por contato. O horário de entrega registra apenas resultado simulado. |
| `contact_verification_challenges` | Mantém as constraints de cadastro e passa a admitir finalidades `password_reset` e `recovery_code` exclusivamente no canal e-mail. FK composta vincula titular, solicitação e finalidade. HMAC de destinatário permite revalidar provas no endereço corrente. Índice parcial restringe um desafio aberto por solicitação e e-mail. |
| `authentication_rate_limits` | Quatro escopos adicionais `recovery_ip`, `recovery_identity`, `recovery_contact` e `recovery_request`. O HMAC separa as operações. |

A fila e os registros de segurança usam o mesmo PostgreSQL. A limpeza por retenção elimina material técnico e mantém credenciais, sessões históricas conforme suas próprias regras e contatos. [Operação DEV](../operations/PASSWORD_RECOVERY_DEV.md)

## MFA de clientes do RF009

| Tabela | Finalidade e integridade |
| --- | --- |
| `customer_mfa_credentials` | UUID v4 com FK restritiva para `users`. Índice parcial único para credencial ativa por cliente. O intervalo TOTP aceito é armazenado como timestamp Unix múltiplo de 30. Retirar uma credencial apaga sua carga cifrada. |
| `customer_mfa_contexts` | UUID v4, finalidade, impressão do digest da senha, expiração, tentativas, consumo e revogação. Contextos de login e retomada usam digests exclusivos de sessão e CSRF. Configurações pendentes guardam carga cifrada e referência à sessão de origem. Provas recentes para recuperação guardam apenas o digest do token. As FKs compostas impedem associar credenciais de outro titular. |
| `customer_mfa_recovery_codes` | UUID v4 e vínculo composto para titular e credencial. Guarda SHA-256 e horários de consumo ou revogação mutuamente exclusivos. |
| `customer_mfa_notifications` | Identificador, evento, destinatário pertencente ao titular e registro de entrega simulada. A fila recebe apenas o UUID. |

As tabelas de verificação e recuperação existentes reconhecem as finalidades `mfa_setup` e `mfa_disable` para e-mails de gestão, sem misturar as provas com cadastro ou redefinição. As cotas reutilizam o armazenamento HMAC do RF008 com finalidades próprias. Credenciais ativadas e códigos vigentes ficam fora da limpeza técnica. [ADR-009](../adr/ADR-009-mfa-de-clientes.md)

## Identidade e isolamento administrativos do RF010

`admin_users` ganha status, papel, digest e validade da autorização inicial e data de desabilitação. `admin_sessions` vincula credencial e revoga sessões legadas sem MFA operacional. `admin_mfa_credentials` mantém a credencial ativa por titular e o último intervalo aceito. `admin_mfa_codes` usa digest e FK composta para a credencial do mesmo titular. `admin_auth_contexts` usa UUID, tipo, finalidade, digests, expiração, tentativas e vínculo à credencial e sessão quando aplicável. `admin_rate_limits` guarda contadores HMAC independentes. `admin_audit_events` guarda UUID, ator, origem, ação, resultado, recurso, correlação e instante. [Matriz](POSTGRESQL_ACCESS.md)

O RF026 reaproveita `admin_sessions.last_seen_at` para a inatividade e o índice único dos contadores em `admin_rate_limits`. Os escopos `session_query_identity` e `invalid_session_query_ip` usam a mesma tabela, com janelas e identificadores HMAC distintos. A constraint `admin_context_kind` exige UUID v4 nas provas de mutação vinculadas a cápsulas existentes. Provas anteriores de transição sem UUID e de alteração de termos são preservadas apenas como registros consumidos ou revogados. Nenhum grant adicional é necessário. [Rollout e reversão](../operations/ADMINISTRATION_DEV.md)

## Gestão de cápsulas RF011

`admin_users.role` aceita `capsule_operator` com atribuição explícita pelo provisionamento. O RF011 introduziu `capsule_terms_update` em `admin_auth_contexts.purpose`. O RF026 substituiu essa finalidade por `capsule_update` e preservou os contextos antigos encerrados. `admin_audit_events.field_changes` é `jsonb` opcional e guarda apenas campos autorizados, com pares de valor anterior e posterior nos eventos de cápsulas. O campo é privativo da auditoria, com a mesma política de acesso da tabela. [Matriz](POSTGRESQL_ACCESS.md)

## Publicação e capas RF012

`capsules.cover_id` é UUID opcional, indexado e sem default. A FK `(id, cover_id)` para `capsule_covers(capsule_id, id)` impede associação de capa de outra cápsula. `capsules_publication_state` admite `draft`, `published` e `suspended` e exige descrição com conteúdo, abertura, preço, moeda e capa nos estados ativos. Completude temporal, presença do arquivo privado e transições são verificadas na aplicação.

| Tabela e campo | Tipo e garantias |
| --- | --- |
| `capsule_publications.capsule_id` | UUID PK sem default. A FK composta com `currency` referencia o índice único `capsules(id, currency)`. |
| `capsule_publications.published_at` | Timestamp Rails em UTC, obrigatório e sem default. |
| `capsule_publications.currency` | `varchar(3)` obrigatório, fixado pela FK composta após a primeira publicação. |
| `capsule_covers.id`, `capsule_id` | PK UUID com `gen_random_uuid()` e FK UUID obrigatória para a cápsula. Índice da FK e índice único composto para associação inversa. |
| `capsule_covers.width`, `height` | Inteiros obrigatórios entre 1 e 4096 para preservar imagens históricas. O upload atual produz até 800 por 800. |
| `capsule_covers.created_at`, `updated_at` | Timestamps Rails sem default. O UUID identifica o arquivo versionado e a FK composta preserva a associação. |

As referências usam `ON DELETE RESTRICT`. Os binários ficam em volumes
persistentes para thumbnails. A alteração de schema exige copiar e conferir
as capas legadas antes da remoção dos metadados S3.
[Matriz de grants](POSTGRESQL_ACCESS.md) · [Operação DEV](../operations/CATALOG_DEV.md)

## Projeção do catálogo público RF013

`public.public_capsules` é uma view comum, de propriedade do migrador, com `security_barrier = true` e `security_invoker = false`. Expõe somente cápsulas `published` e `suspended` ligadas à capa vigente do mesmo titular. Seu JOIN impede atualização direta e o papel público recebe apenas SELECT. O schema Rails inclui a view após as tabelas e FKs.

| Colunas da view | Tipos e finalidade |
| --- | --- |
| `id`, `name`, `description` | UUID da cápsula, `varchar(150)` e texto de apresentação com até 4096 caracteres. |
| `price_cents`, `currency`, `opening_date`, `state` | `bigint`, `varchar(3)`, `date` e `varchar` das cápsulas visíveis. |
| `cover_id` | UUID para construir a URL estática versionada. |

A view não acrescenta tabelas nem índices. As consultas usam as relações e índices de abertura, identidade e associação de capas existentes. As cotas `catalog_list_ip` e `catalog_detail_ip` conservam a retenção e a proteção HMAC. O escopo de imagem foi removido. [Privilégios](POSTGRESQL_ACCESS.md)

## Depósitos individuais RF014

| Coluna | Tipo e restrições |
| --- | --- |
| `id` | PK `uuid`, default `gen_random_uuid()`, CHECK de UUID v4. |
| `user_id`, `capsule_id` | `uuid NOT NULL`, FKs para `users.id` e `capsules.id` com `ON DELETE RESTRICT`. |
| `title` | `varchar(150)` anulável. Metadado privado, apresentado como texto simples. |
| `status` | `varchar NOT NULL DEFAULT 'draft'`, com CHECK exclusivo para `draft`. |
| `created_at`, `updated_at` | `timestamp(6) without time zone NOT NULL`, gravados em UTC pelo Rails, sem default no banco. |

Os índices em `(user_id, created_at, id)` e `(user_id, capsule_id, created_at, id)` atendem à listagem do titular com e sem filtro. O índice de `capsule_id` atende à FK e à verificação administrativa de compromissos. O par titular/cápsula admite repetição. Rails e os grants operacionais restringem alterações aos campos do título e da última atualização.

A criação toma `FOR SHARE` na cápsula publicada e avalia o prazo civil antes do INSERT, na mesma transação. O lock é incompatível com a escrita administrativa e compatível com criações simultâneas. [Privilégios](POSTGRESQL_ACCESS.md)

## Vídeos temporários

| Coluna | Tipo e restrições |
| --- | --- |
| `id` | PK `uuid` sem default, gerado no servidor, CHECK de UUID v4. |
| `deposit_id` | `uuid NOT NULL`, FK para `deposits.id` com `ON DELETE RESTRICT`, índice único. |
| `storage_key` | `varchar NOT NULL`, índice único e CHECK que vincula a chave aos UUIDs do depósito e do vídeo. |
| `byte_size` | `bigint NOT NULL`, CHECK de 1 a 67108864 bytes. |
| `content_type` | `varchar NOT NULL`, CHECK de `video/mp4`, `video/quicktime` e `video/webm`. |
| `status` | `varchar NOT NULL`, CHECK para `uploaded`, `validating`, `validated`, `rejected` e `validation_failed`, com regras de estado e códigos permitidos. |
| `uploaded_at`, `expires_at` | `timestamp(6) without time zone NOT NULL`, UTC via Rails. CHECK de intervalo exato de 24 horas. |
| `created_at`, `updated_at` | `timestamp(6) without time zone NOT NULL`, UTC via Rails. |

As colunas obrigatórias carecem de default no banco. A substituição troca a linha sob lock do depósito após a confirmação do novo objeto. A migration do RF015 cria a tabela e protege referências existentes contra remoção em rollback. O RF016 adiciona as colunas abaixo, todas anuláveis e sem default.

| Coluna | Tipo | Finalidade |
| --- | --- | --- |
| `duration_ms` | `bigint` | Duração de 1 a 60.000 ms quando validado. |
| `width`, `height` | `integer` | Dimensões codificadas positivas. |
| `video_codec`, `audio_codec`, `container_format` | `varchar` | Identificadores técnicos autorizados. Áudio é opcional. |
| `frame_rate` | `numeric(12,6)` | FPS médio positivo quando representável. |
| `validation_started_at`, `validated_at` | `timestamp(6) without time zone` | Início da tentativa e conclusão bem-sucedida antes da expiração, em UTC. |
| `validation_error_code` | `varchar` | Motivo normalizado autorizado pelo CHECK do estado. |
| `validation_job_id`, `validation_requested_at` | `uuid`, `timestamp(6) without time zone` | Identidade do Active Job e horário da última solicitação manual aceita. |

Os CHECKs exigem metadados técnicos e conclusão para `validated` e reservam esses campos ao resultado bem-sucedido. O UUID do Active Job usa o índice já existente de `solid_queue_jobs.active_job_id` para consultar a execução. A retenção da fila é independente da referência de vídeo. [Privilégios](POSTGRESQL_ACCESS.md)

O RF017 adiciona `video_profile varchar(64)`, `compatibility_status varchar(32)` e `compatibility_error_code varchar(64)`, anuláveis e sem default. O CHECK exige que uma classificação pertença a um vídeo validado e que apenas a classificação `unsupported` tenha código de erro. Um original previamente validado sem perfil pode armazenar um UUID de job temporário para receber a classificação.

## Processamento de vídeos RF017

| Coluna | Tipo e restrições |
| --- | --- |
| `id` | PK `uuid` sem default, UUID v4 gerado pelo servidor. |
| `deposit_video_id` | `uuid NOT NULL`, referência única a `deposit_videos.id` com `ON DELETE RESTRICT`. |
| `video_profile`, `operation`, `status` | `varchar(64/16/32) NOT NULL`. CHECKs de operação `remux` ou `transcode` e estados `queued`, `processing`, `processed`, `processing_failed`, `cancelled`. Índice parcial de estados ativos. |
| `output_storage_key`, `output_content_type` | `varchar(180/32)`. O CHECK identifica o prefixo temporário e o UUID do processamento. Índice único parcial para chave presente. |
| `output_byte_size`, `output_duration_ms` | `bigint`. CHECKs de 1 a 40.000.000 bytes e de 1 a 60.000 ms. |
| `output_width`, `output_height`, `output_frame_rate` | `integer`, `integer`, `numeric(12,6)`. Dimensões positivas dentro de 1920 × 1080 ou 1080 × 1920 e FPS positivo de até 30. |
| `output_video_codec`, `output_audio_codec` | `varchar(64)`. H.264 e AAC opcional. |
| `processing_error_code`, `processing_job_id`, `attempt_count` | `varchar(64)` anulável, `varchar(36) NOT NULL` e `integer NOT NULL DEFAULT 0`. |
| `requested_at`, `started_at`, `completed_at`, `created_at`, `updated_at` | `timestamp(6)` sem fuso, UTC. Início e conclusão têm nulabilidade e ordem condicionadas ao estado. |

Somente `processed` admite os metadados do objeto confirmado. Os campos do resultado ficam nulos nos outros estados. A chave usa um UUID independente para cada tentativa. O prazo vem de `deposit_videos.expires_at`. Uma nova solicitação depois de falha ou cancelamento reutiliza a referência e troca o ID do job.

## Pré-visualização e aprovação RF018

`deposit_videos` acrescenta `content_sha256 varchar(64)` anulável, `original_storage_status varchar(16) NOT NULL DEFAULT 'available'` e `original_discarded_at timestamp` anulável. O digest exige 64 caracteres hexadecimais minúsculos e classificação compatível. `discard_pending` e `discarded` exigem vídeo validado que necessitou de processamento e ausência de job de validação. Somente `discarded` exige timestamp de descarte. A checagem de estado permite enfileirar a revalidação de um compatível que ainda esteja sem hash.

`deposit_video_processings` acrescenta `output_sha256 varchar(64)` e `output_version_id uuid`, ambos anuláveis para registros legados. Quando preenchidos, o CHECK exige par completo, digest hexadecimal minúsculo e UUID v4 igual ao último segmento da chave já confirmada, com estado `processed`. O índice único em `(deposit_video_id, id, output_version_id)` é alvo da FK composta da aprovação.

`deposit_video_approvals` tem PK UUID v4 gerada na API e índice único em `deposit_video_id`. A FK para o vídeo é restritiva. A FK composta restritiva em `(deposit_video_id, deposit_video_processing_id, content_version_id)` vincula aprovações processadas ao resultado exato daquele vídeo. Para o original, `deposit_video_processing_id` é nulo e `content_version_id` é o próprio UUID do vídeo. Todos os demais campos são obrigatórios: `source varchar(9)`, `video_profile varchar(64)`, `content_sha256 varchar(64)`, `byte_size bigint`, `approved_at`, `created_at` e `updated_at` como timestamps UTC. O CHECK limita a origem, o perfil, o formato do digest e o tamanho entre 1 e 40.000.000 bytes. O processo público pode inserir e excluir aprovações. Atualizações exigiriam privilégios ausentes nos papéis operacionais.

O rollback recusa execução se houver aprovação ou qualquer original com descarte iniciado. Em base elegível, a reversão remove as identidades RF018 e cancela referências pendentes de revalidação de originais já classificados. O procedimento de backfill é separado da migration. [Operação DEV](../operations/STORAGE_DEV.md)

## Parâmetros criptográficos RF019

| Coluna | Definição |
| --- | --- |
| `id` | UUID, PK, default `gen_random_uuid()` |
| `capsule_id` | UUID obrigatório com FK para `capsules.id`, `ON DELETE RESTRICT` e `ON UPDATE RESTRICT` |
| `environment` | Texto obrigatório. CHECK restringe a `DEV`, `STAGING` ou `PROD`. |
| `master_id` | Texto obrigatório. CHECK exige de 1 a 256 bytes. A aplicação verifica UTF-8, caracteres de controle e conteúdo do rótulo. |
| `salt` | `bytea` obrigatório, CHECK de 32 bytes e índice único global |
| `crypto_version`, `key_generation` | Inteiros obrigatórios. CHECK exige 1 para ambos. |
| `created_at` | `timestamp(6) without time zone`, obrigatório, persistido em UTC |

O índice único de `(capsule_id, key_generation)` garante a associação única. A tabela histórica usa apenas `created_at`. `protect_capsule_parameters` rejeita UPDATE, DELETE e TRUNCATE. `protect_capsule_uuid` rejeita alterações de UUID em `capsules`, inclusive em cápsulas legadas. O dump do schema recria os gatilhos e as funções. A função `capsule_has_crypto_history(uuid)` retorna somente a presença de histórico de parâmetros na auditoria administrativa. [Privilégios](POSTGRESQL_ACCESS.md)

## Custódia de chaves RF020

`capsule_operational_keys` tem PK UUID com default `gen_random_uuid()`.
Todas as colunas são obrigatórias. A FK UUID `capsule_key_parameter_id`
restringe atualização e exclusão do parâmetro e tem índice único.
`wrapped_key` e `key_identity` são `bytea`. O primeiro tem entre 112 e
360 bytes em múltiplos de 8. A identidade tem exatamente 32 bytes e índice
único. `kek_id` é texto ASCII com tamanho entre 1 e 64 e formato validado.
`wrap_algorithm` é texto fixado em AES-256-KWP e `wrap_format_version` é
inteiro fixado em 1. `created_at` é timestamp UTC original do cadastro.

`capsule_key_custody_states` tem PK inteira fixa em 1, com `kek_id` no
mesmo formato e dois HMACs `bytea` de 32 bytes em `kek_check` e
`identity_check`. Ambos são obrigatórios. O gatilho de imutabilidade das
duas tabelas veta UPDATE, DELETE e TRUNCATE. A migration recusa reversão
quando existe material encapsulado. A carga do schema reinstala os gatilhos.

`admin_auth_contexts.capsule_uuid` é UUID v4 obrigatório para a finalidade
`capsule_key_provision` e nulo nas demais. A autorização usa o UUID para
restringir a operação à associação informada. A existência da cápsula é
verificada no provisionamento. [Custódia](../crypto/CAPSULE_KEY_CUSTODY.md)

## Autoridade de nonces RF021

O schema `nonce_authority` vive em outro PostgreSQL. `capsule_nonce_states`
tem PK UUID gerada pelo PostgreSQL, UUID histórico e identidade HMAC
`bytea` de 32 bytes, ambos únicos, ambiente DEV e versões inteiras fixadas
em 1. O identificador histórico atravessa os bancos por validação explícita
em vez de FK. Todos os campos da linha são obrigatórios. Contador,
operações e blocos são `bigint` com default zero. O contador é igual ao
total de operações, os valores são não negativos, e CHECKs limitam o
orçamento e a coerência dos blocos consumidos. Os timestamps UTC são
`timestamptz` e vêm do servidor da autoridade. O registro é monotônico e
os gatilhos vetam redução, alteração histórica, exclusão e truncamento.

`control` fixa a linha única de autorização, com UUID da autoridade, UUID
da época, âncora de continuidade do RF020, ambiente DEV ou TEST, política
e estado obrigatório. O instante de início do servidor fica associado a
cada ativação. `events` registra inicialização, transição global, mudança
de nível e a primeira recusa de orçamento de cada cápsula. A tabela cresce
pelas transições e inicializações. A reversão estrutural é irreversível.

## Catálogo de preservação RF023

As três tabelas usam PK UUID com default `gen_random_uuid()` e timestamps UTC sem default. A migration `20261214120000` cria o índice único de `deposits(id, capsule_id)` para a FK composta.

| Tabela | Campos e invariantes |
| --- | --- |
| `encrypted_objects` | UUIDs de cápsula, depósito, titular, revisão e tentativa obrigatórios, com tentativa única. Finalidade controlada, versões inteiras v1, tamanho em bigint e SHA-256 de 32 bytes em bytea. O envelope tem 83 bytes além do plaintext. FK para cápsula e FK composta para depósito e cápsula, ambas restritivas. Para vídeo, a aprovação UUID e o snapshot JSONB com revisão, origem, chave, tamanho e digest históricos são obrigatórios. Mensagem, neste RF, usa UUID de revisão sintética. O histórico da aprovação permanece consultável após sua remoção pelo RF018. |
| `encrypted_object_replicas` | Envelope, papel e prefixo obrigatórios. Unicidade por envelope e papel e por papel e prefixo. Contador de execução começa em zero. Tamanho bigint, SHA-256 bytea de 32 bytes, instantes de última execução e verificação, candidato verificado e código de erro são opcionais. A FK composta garante que o candidato selecionado pertence à própria cópia. |
| `encrypted_object_transfers` | Réplica obrigatória com FK restritiva e instante de criação. O UUID persistido identifica a localização S3 do PUT e permite recuperar resultados incertos. |

O índice de `recover_at` torna a recuperação por lote indexada. Índices parciais garantem uma seleção de vídeo por depósito e uma de mensagem por UUID de revisão e depósito. Triggers protegem os dados históricos e impedem transição para `redundant_verified` sem duas linhas verificadas com o digest e tamanho esperados. RLS permite ao papel criptográfico atualizar apenas a réplica primária e criar apenas candidatos primários. O papel de replicação pode criar candidatos secundários. Funções, triggers e políticas fazem parte do carregamento de `db/schema.rb`. [SQL](../../db/encrypted-object-constraints.sql)

### Integridade e recuperação RF024

| Estrutura | Campos e garantias |
| --- | --- |
| `encrypted_object_replicas` | `health_state` obrigatório com default `verification_pending`. `conclusive_state` é opcional. O modelo guarda as últimas e próximas verificações, última verificação integral bem-sucedida, tamanho observado bigint e SHA-256 observado bytea. Campos opcionais de despacho, lease, token UUID, tipo de execução, recuperação vencida e erro sanitizado. Contadores inteiros com default zero. Índices parciais por vencimento e UUID. |
| `encrypted_object_transfers` | Candidatos corretivos registram `replaces_transfer_id` UUID e a última observação conclusiva da seleção afetada. A FK composta exige que o candidato substituído exista na mesma réplica. O índice parcial atende a reconciliação por réplica, localização anterior e criação. |
| `encrypted_storage_incidents` | UUID, associação opcional ao envelope com FK restritiva, papel opcional do storage, categoria, gravidade, estado, primeira e última ocorrência, quantidade, código sanitizado e resolução opcional. Índice único parcial deduplica incidentes abertos. Índices descendentes sustentam a paginação por data e UUID. |
| `encrypted_storage_controls` | PK textual limitada a `primary`, `secondary` ou `scheduler`. Guarda timestamps de observação, retomada, execução e coleta, e o snapshot operacional em JSONB. |

O trigger de réplica protege a identidade e só aceita nova seleção verificada quando o candidato pertence à mesma réplica, referencia a seleção imediatamente anterior e o envelope preservado corresponde ao tamanho e digest confiáveis. A seleção corretiva exige uma lease de reparo vigente. O trabalho de rede acontece fora da transação. [Operação RF024](../operations/ENCRYPTED_INTEGRITY_DEV.md)
