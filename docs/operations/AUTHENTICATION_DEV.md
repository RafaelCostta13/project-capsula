# Autenticação no ambiente DEV

## Configuração

Use a composição base e prepare o banco conforme o README. Para receber HTTP local, use `compose.replicas.yaml`, que publica a API em portas dinâmicas de loopback e usa somente API, worker e PostgreSQL.

Configure `AUTH_ALLOWED_ORIGINS` com origens completas e exatas separadas por vírgula. No exemplo DEV, o frontend em `http://localhost:5173` e a API em `http://localhost:<porta>` usam o mesmo hostname para leitura do cookie CSRF. Configure `AUTH_COOKIE_SECURE=false` apenas para esse HTTP local. Para gerar a chave de HMAC, use `openssl rand -hex 32` e grave a saída em `.env` ignorado pelo Git. Mantenha o mesmo valor em todas as réplicas. Evite exibir a configuração resolvida ou habilitar trace no shell.

| Variável | Perfil inicial |
| --- | --- |
| `AUTH_USER_SESSION_TTL_SECONDS` | 86400, validade absoluta. |
| `AUTH_USER_IDLE_TIMEOUT_SECONDS` | 3600, inatividade. Deve caber na validade absoluta. |
| `AUTH_SESSION_TOUCH_INTERVAL_SECONDS` | 60, menor que o limite de inatividade. |
| `AUTH_LOGIN_IDENTITY_MAX_ATTEMPTS`, `AUTH_LOGIN_IDENTITY_WINDOW_SECONDS` | 5 por 900 segundos. |
| `AUTH_LOGIN_IP_MAX_ATTEMPTS`, `AUTH_LOGIN_IP_WINDOW_SECONDS` | 30 por 900 segundos. |
| `AUTH_SESSION_RETENTION_SECONDS` | 604800 após expiração absoluta ou revogação. |
| `AUTH_RATE_LIMIT_RETENTION_SECONDS` | 86400 após o fim da janela. |
| `AUTH_RATE_LIMIT_HMAC_SECRET` | 64 caracteres hexadecimais minúsculos gerados aleatoriamente. |
| `AUTH_ALLOWED_ORIGINS`, `AUTH_COOKIE_SECURE` | Lista exata de origens e configuração de transporte do cookie. |

```sh
dc() { docker compose -f compose.yaml -f compose.replicas.yaml "$@"; }
dc build app
dc run --rm bootstrap
dc run --rm migrate
dc up -d --wait --scale app=2 --scale worker=2
dc port --index 1 app 3000
dc port --index 2 app 3000
```

## Dados sintéticos para ensaio

Em projeto DEV descartável, gere uma senha sintética nova e descarte-a após o ensaio. O comando abaixo cria um cliente comum com dois e-mails e um telefone de teste e não deve ser usado com dados reais. A saída da senha é destinada ao operador local, fora dos logs da aplicação. Guarde-a apenas na sessão de shell ou no cliente de teste.

```sh
export RF005_TEST_EMAIL="rf005-$(openssl rand -hex 8)@example.invalid"
export RF005_TEST_PASSWORD="$(openssl rand -hex 20)"
dc exec -T -e RF005_TEST_EMAIL -e RF005_TEST_PASSWORD app bin/rails runner - <<'RUBY'
abort unless Rails.env.development? && User.connection_db_config.database == "capsule_development"
User.transaction do
  user = User.create!(name: "Cliente Sintético", adult_declared_at: Time.current, password: ENV.fetch("RF005_TEST_PASSWORD"))
  user.user_emails.create!(email: ENV.fetch("RF005_TEST_EMAIL"), verified_at: Time.current)
  user.user_emails.create!(email: "alt-#{SecureRandom.hex(8)}@example.invalid", verified_at: Time.current)
  user.create_user_phone!(phone_number: "+12025550101", verified_at: Time.current)
end
RUBY
```

Use um cliente HTTP local com cookie jar privado. Mais detalhes sobre parâmetros e status estão no [OpenAPI](../api/openapi.yaml).

1. Envie `POST /api/v1/auth/login` para a primeira porta, com `Origin: http://localhost:5173`, `Content-Type: application/json`, `X-Capsule-Client: web` e JSON de e-mail e senha sintéticos.
2. Faça `GET /api/v1/auth/me` na segunda porta usando os cookies emitidos. A identidade deve coincidir com a do login.
3. Envie `DELETE /api/v1/auth/logout` à segunda porta, com o Origin autorizado, o cookie de sessão e `X-CSRF-Token` contendo o valor do cookie CSRF corrente.
4. Consulte a primeira porta com o cookie antigo. A resposta esperada é HTTP 401.
5. Para observar a cota compartilhada, distribua tentativas para a mesma identidade sintética entre as duas portas na mesma janela. Ambas respondem 429 quando a cota se esgota. Siga o `Retry-After` para a janela seguinte.

Uma falha de CSRF exige conferir origem, cabeçalho e par de cookies da sessão corrente. Verifique hostname e Scheme caso o navegador não aceite ou não envie os cookies. Para CORS, compare exatamente esquema, host e porta e confira os cabeçalhos de preflight. Em 503 de login, revise a configuração da aplicação e o PostgreSQL. Em 429, aguarde a janela informada. A identidade é normalizada antes da contagem.

## Testes e limpeza

```sh
RAILS_ENV=test docker compose run --rm migrate
RAILS_ENV=test docker compose run --rm migrate bundle exec rspec
dc exec -T worker bin/rails runner 'AuthenticationCleanupJob.perform_now'
dc stop
unset RF005_TEST_EMAIL RF005_TEST_PASSWORD
```

O worker DEV agenda a limpeza a cada hora. A execução manual é opcional. Cada tabela tem lotes de até 500 com lock `SKIP LOCKED`. A limpeza só remove sessões depois da retenção por expiração absoluta ou revogação e contadores depois da janela mais a retenção. Sessões que expiraram apenas por inatividade podem permanecer registradas até esse prazo técnico, com acesso já recusado. O job não remove identidades ou conteúdo. Use comandos de operação com o mesmo conjunto de arquivos Compose usado para iniciar os serviços.
