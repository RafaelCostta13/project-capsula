# Operação do cadastro DEV

Use um projeto Compose descartável com dados exclusivamente sintéticos. Prepare `.env` e siga o [guia de autenticação DEV](AUTHENTICATION_DEV.md) para gerar o segredo HMAC e definir a origem exata. Para o ensaio local, use `AUTH_ALLOWED_ORIGINS=http://localhost:5173`, `AUTH_COOKIE_SECURE=false` e `REGISTRATION_ENABLED=true`. Use o hostname `localhost` nas duas APIs para preservar o escopo dos cookies.

```sh
dc() { docker compose -p capsule-registration-dev -f compose.yaml -f compose.replicas.yaml "$@"; }
dc build app
dc run --rm bootstrap
dc run --rm migrate
dc up -d --wait --scale app=2 --scale worker=2
dc port --index 1 app 3000
dc port --index 2 app 3000
```

Em instalações existentes, execute a migration uma vez antes de recriar os processos. O requisito depende somente do PostgreSQL, Puma e Solid Queue.

## Ensaiar o contrato

1. Envie `POST /api/v1/registration` para a primeira porta com Origin autorizado, `Content-Type: application/json` e `X-Capsule-Client: web`. Use nome sintético, senha UTF-8 com pelo menos 15 caracteres e no máximo 72 bytes, `adult_declared: true`, dois e-mails em `example.invalid` e telefone sintético em formato internacional. A resposta 201 inclui `version: 0` e os contatos não verificados.
2. Faça `GET /api/v1/registration/me` pela segunda porta reutilizando o cookie de cadastro. Configure seu cliente local para enviar cookies mesmo quando portas diferem. Use um cookie jar privado.
3. Faça `PATCH /api/v1/registration/contacts` pela segunda porta com o JSON de senha, versão atual e pelo menos um entre `emails` e `whatsapp`. Envie Origin e `X-CSRF-Token` do cookie CSRF. A resposta atualiza a versão e os cookies.
4. Consulte a primeira porta com o novo cookie e confirme os contatos. Use o cookie antigo para comprovar HTTP 401.
5. Faça `POST /api/v1/registration/resume` pela primeira porta com cabeçalhos pré-sessão e o JSON de um e-mail associado e senha. Use os novos cookies retornados.
6. Faça `DELETE /api/v1/registration/session` pela segunda porta com Origin autorizado e CSRF da sessão corrente. A resposta 204 encerra e limpa o contexto. O cookie velho recebe 401 nas duas portas.

O cadastro permanece pendente após os ensaios. Expiração e logout encerram a sessão sem apagar a reserva ou a identidade. O prazo e o intervalo de atividade usam os valores definidos no guia RF005. [Contrato OpenAPI](../api/openapi.yaml)

## Diagnóstico e validação

- Para 403, confira Origin, método e cabeçalhos de preflight, e confira o cookie CSRF atual. O mesmo hostname deve ser usado para releitura do cookie CSRF.
- Para 404, confirme o ambiente Rails e a configuração de habilitação. Em 409, consulte o cadastro novamente e use a versão corrente quando disponível. Sessão já revogada exige retomada.
- Para 429, siga Retry-After. As duas réplicas usam as mesmas cotas por finalidade. Caso haja 503, verifique PostgreSQL, origens autorizadas e chave HMAC externa.

```sh
RAILS_ENV=test docker compose run --rm migrate
RAILS_ENV=test docker compose run --rm migrate bundle exec rspec spec/requests/registration_spec.rb spec/services/registration
dc stop
```

A suíte usa dados sintéticos e verifica concorrência com conexões PostgreSQL reais. O ensaio de rollback deve usar um banco descartável. A reversão descarta sessões e metadados de cadastro e os contadores técnicos exclusivos do RF006. [Detalhes do banco](../database/SCHEMA.md)
