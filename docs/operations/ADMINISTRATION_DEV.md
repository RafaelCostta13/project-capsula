# Operação administrativa em DEV

Desde o RF019, a criação de cápsulas requer `CAPSULE_CRYPTO_ENVIRONMENT=DEV`
e `CAPSULE_CRYPTO_MASTER_ID` explícito com um rótulo sintético. O override
`compose.admin-dev.yaml` encaminha ambos ao processo administrativo. O TEST
usa outro banco e um rótulo sintético próprio. A consulta e a exportação
históricas seguem disponíveis durante uma mudança da configuração de criação.
[Rotas e cadastro legado](../crypto/CAPSULE_API_INTEGRATION.md)

## Preparação

Preencha os seis segredos PostgreSQL independentes de `.env.example` na configuração local. Use segredos novos em volumes novos. Para adotar um volume anterior, informe a senha PostgreSQL de bootstrap já usada pelo volume. O bootstrap transfere os objetos legados de `capsule_dev`, desativa o login antigo e permite repetir a configuração com os mesmos valores. Faça a atualização sem instâncias antigas atendendo.

```sh
docker compose build app
docker compose run --rm bootstrap
docker compose run --rm migrate
docker compose up -d --wait app worker
```

O container `app` usa `API_PROFILE=public`; `api-internal` usa `API_PROFILE=admin`. O servidor recusa um perfil ausente, desconhecido ou incompatível com o papel PostgreSQL. A API administrativa também exige uma origem válida e as duas chaves administrativas. Gere `ADMIN_AUTH_RATE_LIMIT_HMAC_SECRET` e `ADMIN_TOTP_ENCRYPTION_KEY` separadamente com `openssl rand -hex 32`. Essas chaves são exclusivas da administração.

No Compose base, `api-internal` fica em uma rede privada sem publicação de portas. O override abaixo publica apenas em loopback. O exemplo usa origem privada `http://localhost:5174` e cookies HTTP locais em DEV. Para HTTPS, use a configuração Secure e a origem exata correspondente.

```sh
docker compose -f compose.yaml -f compose.admin-dev.yaml up -d --wait api-internal
curl -fsS http://localhost:3001/api/v1/health/live
curl -fsS http://localhost:3001/api/v1/health/ready
```

## Provisionamento e primeiro acesso

Em terminal interativo, use um e-mail e nome sintéticos em DEV. A primeira senha é lida sem eco. A autorização temporária sai somente pelo terminal, com armazenamento de logs do serviço de provisionamento desabilitado. Entregue a autorização por canal seguro separado do usado para a senha. A validade padrão é de 30 minutos.

```sh
docker compose run --rm provision create operador@example.invalid "Operador sintético" security_operator
docker compose run --rm provision reissue operador@example.invalid
docker compose run --rm provision disable operador@example.invalid
docker compose run --rm provision prune
```

`reissue` só atua em contas pendentes e invalida os contextos anteriores. `disable` revoga sessões e contextos sem apagar a identidade. `prune` remove registros técnicos expirados após retenção de sete dias e limpa cargas pendentes; a auditoria é preservada.

Para provisionar um operador autorizado a consultar, criar e editar rascunhos, use `capsule_operator` como papel. A administração utiliza a mesma ativação de primeiro acesso. Solicite a prova `capsule_create` em `POST /api/v1/admin/auth/proofs` para criar um rascunho. Para editar qualquer campo, solicite `capsule_update` com `capsule_uuid` e envie `authorization_token` no PATCH junto do `lock_version` atual. [Contrato administrativo](../api/admin.openapi.yaml)

1. Envie o e-mail e a senha inicial a `POST /api/v1/admin/auth/login`. Com `provisioning_required`, guarde o contexto e envie autorização inicial e uma senha diferente a `/provision/setup`, com Origin e CSRF do contexto.
2. Configure o autenticador com os dados Base32 ou otpauth e confirme por TOTP em `/context/confirm`. Guarde os dez códigos retornados em local seguro.
3. Faça novo login com a nova senha. Complete `/mfa` com um TOTP ainda não usado. A sessão completa expira após 30 minutos de inatividade por padrão e dura no máximo oito horas. Cada contexto temporário dura até cinco minutos.
4. Quando usar um código de recuperação em `/mfa`, o contexto só permite iniciar e confirmar a troca em `/context/setup` e `/context/confirm`, ou encerrar em `DELETE /context`. Após a troca, faça novo login com TOTP.
5. Em sessão completa, as ações sensíveis começam em `/proofs` com senha, TOTP e finalidade. Envie a autorização opaca à ação correspondente. [OpenAPI privado](../api/admin.openapi.yaml)

As cotas padrão usam janelas de quinze minutos com 30 tentativas por IP, cinco por identidade e cinco por contexto quando aplicável, separadas por operação. `GET /api/v1/admin/auth/me` usa uma cota PostgreSQL independente de 60 por identidade em janela fixa de 60 segundos. Configure `ADMIN_SESSION_QUERY_LIMIT` entre 1 e 1.000. Sessões inválidas têm cota própria de 30 por IP em 15 minutos. O 429 informa os segundos restantes em `Retry-After`, exposto ao JavaScript apenas para origens administrativas autorizadas. Consultas de identidade podem confirmar a sessão mas não contam como atividade.

### Transição para o RF026

Interrompa o tráfego nos processos administrativos e de custódia. Rode o migrador uma vez, reaplique os grants e inicie as versões compatíveis em conjunto. A migration revoga as sessões administrativas anteriores e as provas anteriores de edição e transição ainda abertas. Cada administrador precisa entrar novamente com senha e TOTP. Assim, a ampliação do prazo não reativa uma sessão já expirada. Contextos intermediários e suas validades permanecem sob as regras de login existentes.

Use `ADMIN_IDLE_TIMEOUT_SECONDS=1800` nos processos privados. Instalações que já fixaram `900` no arquivo de ambiente devem atualizá-lo explicitamente para aplicar a decisão de 30 minutos. `ADMIN_SESSION_TTL_SECONDS` tem padrão e teto de `28800`. Use os mesmos valores em todas as instâncias. Antes de ampliar a inatividade em outra mudança de configuração, revogue as sessões existentes para evitar reativação. O rollback da constraint exige drenar o tráfego e aguardar a limpeza normal dos contextos emitidos pelo RF026. A reversão não restaura as sessões revogadas.

O desenho de produção ainda depende de VPN e firewall privados, gestão de segredos e recuperação de infraestrutura, verificação de permissões, continuidade operacional e armazenamento externo da auditoria. [Acesso PostgreSQL](../database/POSTGRESQL_ACCESS.md) · [Backlog](../project/TECHNICAL_REVIEW_BACKLOG.md)

## Publicação e capas em DEV

Provisione `capsule_publisher` pelo mesmo comando interativo. O perfil de
thumbnails usa volumes persistentes dedicados. O upload aceita PNG, JPEG e
WebP estáticos. O ImageMagick valida e reduz para até 800 × 800 com proporção
preservada, remove metadados desnecessários e gera WebP com qualidade 80.
A prévia administrativa continua autenticada. A cápsula em rascunho guarda
a capa apenas no volume privado. Use a versão atual da cápsula e as provas
de transição previstas no contrato. Envie a prova `capsule_cover_replace` no
cabeçalho `X-Admin-Authorization` do PUT. No DELETE, envie `authorization_token`
com a prova `capsule_cover_remove`. Ambas exigem o UUID da cápsula na emissão.
[Instalação e migração](CATALOG_DEV.md) · [OpenAPI](../api/admin.openapi.yaml)

## Custódia RF020

O publicador de cápsulas pode emitir uma prova vinculada à cápsula, cadastrar
a chave no perfil privado `api-custody` e consultar seu estado na API
administrativa. Os caminhos, a instalação dos dois arquivos e a recuperação
controlada estão no [procedimento de provisionamento DEV](CAPSULE_KEY_PROVISIONING.md).
