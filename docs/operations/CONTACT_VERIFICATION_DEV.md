# Verificação simulada em DEV

Prepare o cadastro com dados sintéticos e aplique a migration uma vez. Atualize todas as APIs e workers antes de habilitar o RF007. O serviço requer `REGISTRATION_ENABLED=true` e `CONTACT_VERIFICATION_ENABLED=true` em development ou test. Gere dois valores independentes com `openssl rand -hex 32` e configure `CONTACT_VERIFICATION_HMAC_SECRET` e `CONTACT_VERIFICATION_DELIVERY_SECRET` externamente, iguais na API e nos workers do mesmo ambiente. Use valores diferentes da chave de rate limiting e dos segredos dos demais ambientes. [Cadastro DEV](REGISTRATION_DEV.md)

| Variável | Padrão DEV |
| --- | --- |
| `CONTACT_VERIFICATION_TTL_SECONDS` | 600 segundos |
| `CONTACT_VERIFICATION_MAX_ATTEMPTS` | 5 |
| `CONTACT_VERIFICATION_COOLDOWN_SECONDS` | 60 segundos entre envios do contato |
| `CONTACT_VERIFICATION_HOURLY_LIMIT` | 5 emissões por contato em uma hora móvel |
| `CONTACT_VERIFICATION_RETENTION_SECONDS` | 604800 segundos após expiração para excluir o desafio técnico |

Os limites complementares são de 60 solicitações por IP, 20 por usuário e 15 por contato para emissão e de 120, 60 e 30 para confirmação, respectivamente, em janelas fixas de uma hora. A cota de contato na confirmação aplica-se a desafios correntes e entregues. Um 429 informa `Retry-After`. Monitoramento e bloqueio de borda esperam homologação.

Após iniciar API, PostgreSQL e worker, use os UUIDs do `GET /api/v1/registration/me`. Envie `POST /api/v1/registration/verifications` com JSON `channel` e `contact_id`, cookie restrito, Origin e cabeçalho CSRF. O 202 fornece UUID e expiração do desafio. O worker simula a entrega e grava seu horário. Falha temporária aciona até três execuções do mesmo job com intervalo de cinco segundos. O prazo e a versão continuam valendo em cada execução. Em DEV, o adaptador descarta a mensagem simulada. A captura é exclusiva do teste automatizado em memória.

Execute a jornada de confirmação com o adaptador de teste para capturar o código e enviar `POST /api/v1/registration/verifications/{id}/confirm` com `{"code":"<seis dígitos>"}` e os mesmos controles do cadastro.

```sh
RAILS_ENV=test docker compose run --rm migrate
RAILS_ENV=test docker compose run --rm migrate bundle exec rspec spec/requests/contact_verification_spec.rb spec/services/contact_verification
```

A troca das chaves invalida códigos ainda pendentes. Faça a mudança em conjunto na API e nos workers e solicite nova emissão. A manutenção horária limpa cargas expiradas e, no prazo configurado, desafios técnicos. A reversão da migration só é admitida antes da primeira conclusão cadastral. Depois desse ponto, mantenha em serviço somente versões que bloqueiem o login normal para `contacts_verified`, mesmo com a verificação desligada. [API](../api/openapi.yaml) · [Schema](../database/SCHEMA.md)
