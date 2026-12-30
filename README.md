# Capsule API

Backend Rails API Only do Projeto Cápsula. A versão 0.24.0 verifica continuamente a integridade dos envelopes preservados, restaura cópias nos dois sentidos e oferece acompanhamento administrativo em DEV e TEST. [Operação de integridade](docs/operations/ENCRYPTED_INTEGRITY_DEV.md) · [RF024](docs/rf/RF024.md)

O titular pode reproduzir, aprovar e revogar a aprovação de vídeos temporários em DEV e TEST. A aprovação é vinculada ao SHA-256 da versão final. A API entrega MP4 privado com suporte a HTTP Range. [Contrato público](docs/api/openapi.yaml) · [RF018](docs/rf/RF018.md)

## Infraestrutura base

Use Docker Engine ou Docker Desktop com Docker Compose v2.24.4 ou superior. A validação inicial usou Docker Engine 29.9.2 e Compose 5.6.1. A imagem executa Ruby 3.4.13, Rails 8.1.4.1, Puma 8.2.0, PostgreSQL 17.12 e Solid Queue 1.7.2. O `Gemfile.lock` fixa as versões de todas as gems, incluindo RSpec, RuboCop, Brakeman e bundler-audit.

```sh
test -e .env || cp .env.example .env
docker compose build app
docker compose run --rm bootstrap
docker compose run --rm migrate
docker compose up -d --wait app worker
docker compose exec -T app ruby bin/check-http
docker compose ps
docker compose logs app worker
```

Preencha em `.env` os seis segredos PostgreSQL antes de executar o bootstrap. O bootstrap prepara os papéis e bancos. Execute `docker compose run --rm migrate` uma vez por ambiente para aplicar migrations e grants antes de iniciar as réplicas. Para iniciar somente os consumidores, use `docker compose up -d --wait worker`. Para parar os serviços, use `docker compose stop`. `docker compose down` remove os containers e mantém o volume por padrão.

A composição base oferece API, PostgreSQL e worker na rede Docker. O override DEV publica a API no localhost e adiciona os dois storages.

## Ambiente DEV completo

Configure as duas identidades S3 em `.env` antes de iniciar.

```sh
dc_dev() { docker compose -f compose.yaml -f compose.dev.yaml "$@"; }
dc_dev up -d --build --wait
dc_dev ps
curl -fsS http://localhost:3000/api/v1/health/live
curl -fsS http://localhost:3000/api/v1/health/ready
```

Com o banco preparado, use o override de réplicas para portas dinâmicas e múltiplos processos.

```sh
docker compose -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml \
  up -d --wait --scale app=2 --scale worker=2
```

A integração interna usa a gem `aws-sdk-s3` 1.247.0. Prepare os buckets Ruby explicitamente com `dc_dev exec -T app bin/rails storage:prepare_dev`. As variáveis `STORAGE_PRIMARY_*` e `STORAGE_SECONDARY_*` selecionam as configurações independentes. O Compose base pode continuar executando sem SeaweedFS.

Os storages só aceitam conexões pela rede interna. Consulte o [guia de storage DEV](docs/operations/STORAGE_DEV.md) para criar os buckets, verificar disponibilidade e executar a suíte isolada com `tests/storage/verify.sh`. Execute `dc_dev stop` para encerrar o ambiente completo preservando os volumes.

Para exercitar vídeos com dados sintéticos, configure as credenciais dedicadas `STORAGE_TEMPORARY_VIDEOS_*`, aplique as migrations e prepare o bucket privado no primário. [Operação de vídeos temporários](docs/operations/STORAGE_DEV.md#vídeos-temporários-rf015)

Liveness retorna `{"status":"ok"}` se o HTTP responde. Readiness retorna o mesmo JSON quando consegue consultar o PostgreSQL e HTTP 503 com `{"status":"unavailable"}` se a consulta falha ou excede o prazo.

## Configuração

| Variável | Finalidade |
| --- | --- |
| `RAILS_ENV` | `development` no Compose. Use `test` nas verificações automatizadas. |
| `HTTP_PORT`, `PORT` | Porta local publicada e porta interna do Puma, respectivamente. |
| `DB_PORT` e senhas PostgreSQL do `.env` | O Compose define host e usuário por serviço e usa a senha correspondente. |
| `POSTGRES_ADMIN_PASSWORD` | Usada pelo PostgreSQL e pelo serviço explícito de bootstrap. |
| `APP_DB_POOL`, `WORKER_DB_POOL`, `DB_POOL` | Pools por serviço no Compose. Fora dele, configure `DB_POOL` por processo. |
| `RAILS_MAX_THREADS`, `WEB_CONCURRENCY` | Threads por processo e quantidade de processos Puma. Zero configura modo simples. |
| `JOB_THREADS`, `JOB_CONCURRENCY` | Threads de cada consumidor e consumidores por supervisor Solid Queue. |
| `SOLID_QUEUE_SHUTDOWN_TIMEOUT` | Prazo de parada do Solid Queue em segundos. Mantenha-o abaixo da tolerância do orquestrador. |
| `REGISTRATION_ENABLED` | Habilita as rotas de cadastro em DEV e testes quando definido como `true`. Desabilitado por padrão. |
| `RAILS_LOG_LEVEL` | Nível dos logs em stdout. |
| `DB_NAME` ou `DATABASE_URL`, `SECRET_KEY_BASE`, `RAILS_ASSUME_SSL` | Configuração externa para staging e produção. `RAILS_ASSUME_SSL=true` pressupõe proxy confiável que termina TLS. |

As variáveis `STORAGE_PRIMARY_*` e `STORAGE_SECONDARY_*` do exemplo identificam endpoints internos, regiões e credenciais DEV. A configuração S3 do cliente usa path-style.

Se a porta local estiver ocupada, altere `HTTP_PORT` e ajuste as URLs. Se readiness retornar 503, consulte `docker compose ps` e `docker compose logs db app` e verifique preparo e credenciais. O bootstrap pode ser repetido com a configuração vigente. Para volumes anteriores, use o procedimento de adoção descrito no guia administrativo.

## Testes e análise

```sh
RAILS_ENV=test docker compose run --rm migrate
RAILS_ENV=test docker compose run --rm migrate bundle exec rspec
docker compose run --rm --no-deps app bundle exec rubocop
docker compose run --rm --no-deps app bundle exec brakeman -q
docker compose run --rm --no-deps app bundle exec bundle-audit check --update
```

O RSpec usa `capsule_test`. O teste da fila gerencia seus próprios processos consumidores. Mantenha os serviços DEV no ambiente `development` durante o teste.

Consulte a [documentação de escalabilidade](docs/architecture/SCALABILITY.md), o [banco de dados](docs/database/README.md), o [contrato OpenAPI](docs/api/openapi.yaml) e o [relatório do RF001](docs/rf/RF001.md).

Execute `tests/storage/verify.sh --ruby` para a integração S3 e a regressão de infraestrutura RF002. Os testes unitários de Storage rodam no RSpec padrão sem SeaweedFS. Consulte o [contrato interno](docs/architecture/STORAGE_INTERFACE.md).

A modelagem inicial usa UUID v4, e-mails canônicos com unicidade no PostgreSQL e relacionamentos sem exclusão em cascata. Para instalações existentes, aplique a migration com o procedimento controlado deste README. Os testes dos models e constraints fazem parte da suíte padrão, que roda sem SeaweedFS. [Modelo de dados](docs/database/DATA_MODEL.md) · [Schema](docs/database/SCHEMA.md) · [Diagramas](docs/database/ERD.md)

Para habilitar autenticação em DEV, aplique a migration e configure a chave HMAC e as origens autorizadas em `.env`. Login, identificação e logout usam cookies e proteção CSRF. A suíte padrão roda com PostgreSQL e dispensa SeaweedFS. [Operação da autenticação](docs/operations/AUTHENTICATION_DEV.md) · [Segurança](docs/security/AUTHENTICATION.md)

Para exercitar o cadastro de clientes, configure `REGISTRATION_ENABLED=true` em DEV após preparar o banco e a autenticação. A conta permanece pendente de verificação. Consulte o [guia DEV](docs/operations/REGISTRATION_DEV.md), a [segurança do cadastro](docs/security/REGISTRATION_SECURITY.md) e o [relatório do RF006](docs/rf/RF006.md).

A verificação simulada usa PostgreSQL e um worker Solid Queue. Habilite `CONTACT_VERIFICATION_ENABLED=true` junto ao cadastro após configurar as duas chaves dedicadas e aplicar a migration. [Guia DEV](docs/operations/CONTACT_VERIFICATION_DEV.md) · [Relatório RF007](docs/rf/RF007.md)

A recuperação de senha usa o PostgreSQL e o Solid Queue existentes e fica desativada por padrão. [Guia DEV](docs/operations/PASSWORD_RECOVERY_DEV.md) · [Relatório RF008](docs/rf/RF008.md) · [Backlog de revisão técnica](docs/project/TECHNICAL_REVIEW_BACKLOG.md)

O MFA de clientes vem desabilitado por padrão. A habilitação exige chave dedicada e todas as APIs e workers atualizados. [Operação DEV](docs/operations/CUSTOMER_MFA_DEV.md) · [Relatório RF009](docs/rf/RF009.md)

A API administrativa usa o processo privado `api-internal`. O Compose base mantém suas portas internas. [Operação administrativa DEV](docs/operations/ADMINISTRATION_DEV.md) · [Relatório RF010](docs/rf/RF010.md)

O provisionamento atribui `capsule_operator` para cadastro e `capsule_publisher` para publicar, suspender, retomar, voltar a rascunho e gerenciar capas. Cada criação, edição, transição e gestão de capa exige prova recente de senha e TOTP. As provas para cápsulas existentes são vinculadas ao UUID. A edição exige `lock_version` e retorna HTTP 409 em caso de conflito. [Contrato administrativo](docs/api/admin.openapi.yaml) · [Relatório RF011](docs/rf/RF011.md)

Os perfis de capas e catálogo DEV usam volumes dedicados e Nginx para entregar thumbnails públicas. Ambientes existentes devem copiar as capas legadas antes de migrar o banco. [Catálogo DEV](docs/operations/CATALOG_DEV.md) Publicação em DEV/test mantém a disponibilidade comercial desabilitada. [Operação administrativa](docs/operations/ADMINISTRATION_DEV.md) · [RF012](docs/rf/RF012.md) · [Plano de homologação](docs/project/HOMOLOGATION_PLAN.md)

O catálogo público usa o perfil `app` com uma projeção PostgreSQL de leitura e uma identidade S3 exclusiva para recuperar capas do primário DEV. Cápsulas publicadas e suspensas estão visíveis. A janela civil e a disponibilidade comercial são indicadores independentes. [Guia DEV do catálogo](docs/operations/CATALOG_DEV.md) · [RF013](docs/rf/RF013.md)
