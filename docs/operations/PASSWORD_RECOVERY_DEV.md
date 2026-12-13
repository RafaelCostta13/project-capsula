# Recuperação de senha em DEV

Aplique a migration e atualize todas as APIs e workers antes de configurar `PASSWORD_RECOVERY_ENABLED=true`. Use apenas contas e segredos sintéticos. A configuração de Origin, cookies e HMAC de rate limiting vem do RF005. As duas chaves de HMAC e transporte de desafios são as do RF007, compartilhadas por API e worker. `CONTACT_VERIFICATION_ENABLED` controla o recurso cadastral de forma independente. [Autenticação DEV](AUTHENTICATION_DEV.md) · [Configuração de desafios](CONTACT_VERIFICATION_DEV.md)

| Parâmetro | Padrão |
| --- | --- |
| `PASSWORD_RECOVERY_TTL_SECONDS` | 1800 segundos, com máximo de 1800 |
| `PASSWORD_RECOVERY_RETENTION_SECONDS` | 604800 segundos de retenção técnica |
| Parâmetros `CONTACT_VERIFICATION_*` | PIN válido por 600 segundos, máximo de cinco tentativas, 60 segundos entre emissões e cinco emissões por contato em uma hora móvel |

O limite de tempo de cada prova é o menor entre sua expiração e a da solicitação. A janela fixa de cota adicional dura uma hora. O limite de abertura é de 30 por IP e cinco por e-mail normalizado. A emissão de desafio reserva cotas de 60 por IP, 20 pela identidade inicial, dez por e-mail solicitado e dez por solicitação. A confirmação usa 120 por IP, 60 pela identidade inicial e 25 pela solicitação. A conclusão usa 40 por IP, 20 pela identidade inicial e oito pela solicitação. A emissão autenticada usa cotas próprias por IP, titular e endereço ou desafio, conforme a operação. Um 429 informa `Retry-After`.

1. Abra `POST /api/v1/auth/recovery` com o e-mail e obtenha os cookies exclusivos de recuperação.
2. Peça o desafio com o mesmo e-mail em `POST /api/v1/auth/recovery/challenges` e confirme o código temporário no UUID retornado. Use Origin e CSRF. Um 202 indica aceitação da solicitação.
3. Para o método de dois e-mails, repita a emissão e confirmação informando outro e-mail verificado. Para o método de um e-mail mais código pessoal, use o valor emitido anteriormente com a sessão normal ou de cadastro elegível.
4. Envie a nova senha em `POST /api/v1/auth/recovery/complete`. Inclua `personal_code` ao usar esse método. A resposta 204 confirma a alteração e encerra o contexto.
5. Use a autenticação ou a retomada do cadastro aplicável. O worker simula um aviso de segurança para cada e-mail verificado. A fila registra tentativas posteriores sem reverter o commit da senha.

Para emitir um código pessoal, use a sessão normal elegível ou a sessão de cadastro em `contacts_verified` e peça a prova em `POST /api/v1/auth/recovery/code/challenges`. Confirme em `POST /api/v1/auth/recovery/code` usando o ID, PIN, senha atual e a mesma sessão. Guarde o código retornado em local seguro. A simulação descarta os PINs e avisos enviados. Os testes capturam PINs somente em memória.

```sh
RAILS_ENV=test docker compose run --rm migrate
RAILS_ENV=test docker compose run --rm migrate bundle exec rspec spec/requests/password_recovery_spec.rb spec/services/password_recovery
```

Antes de reverter a migration, desabilite a recuperação e drene os jobs do RF008 na versão que os conhece. O rollback remove solicitações, provas, códigos e avisos do RF008. Senhas já redefinidas e revogações já confirmadas permanecem efetivas. [OpenAPI](../api/openapi.yaml)
