# Catálogo e thumbnails em DEV

A API listará cápsulas publicadas ou suspensas. O catálogo permanece anônimo
e retorna o endereço da thumbnail vigente. O Nginx entrega apenas WebP do
volume público, montado somente para leitura. O volume privado é acessível
à API administrativa e ao migrador. Cada substituição usa um UUID novo.
Arquivos publicados anteriormente podem continuar acessíveis por URL ou
cache após substituição ou retorno a rascunho. A visibilidade do catálogo
e a autorização comercial continuam sob responsabilidade da API.

```sh
dc() {
  docker compose -f compose.yaml -f compose.dev.yaml -f compose.admin-dev.yaml \
    -f compose.covers-dev.yaml -f compose.catalog-dev.yaml "$@"
}
dc build app
dc run --rm bootstrap
dc run --rm migrate
dc up -d --wait app api-internal thumbnails-web
```

O servidor estático DEV escuta em loopback na porta `THUMBNAIL_HTTP_PORT`.
O Compose usa essa porta na URL anunciada por padrão. Sobrescreva
`THUMBNAIL_BASE_URL` ao servir as imagens em outra origem. Fora desse
perfil, sem origem configurada, a API emite `/thumbnails/<UUID>.webp` relativo à
origem pública. A resposta estática usa WebP, ETag e cache público imutável
de sete dias. As respostas JSON preservam `no-store`. A API limita
listagem e detalhe. A proteção de borda do tráfego estático está em RT-036.

## Ambiente com capas legadas

1. Interrompa as escritas administrativas de capas e estados durante o corte.
   Preserve uma cópia do banco e mantenha o bucket antigo e o gateway legado
   disponíveis com credencial somente leitura.
2. Com a versão nova e o schema antigo, execute a tarefa
   `bin/rails thumbnails:import_legacy` sob o migrador. Monte os volumes
   novos e conecte temporariamente o migrador à rede do S3 legado com um
   override operacional. Forneça `THUMBNAIL_IMPORT_ENDPOINT`,
   `THUMBNAIL_IMPORT_ACCESS_KEY_ID`, `THUMBNAIL_IMPORT_SECRET_ACCESS_KEY`,
   `THUMBNAIL_IMPORT_REGION` e `THUMBNAIL_IMPORT_BUCKET` fora do Git.
   A tarefa copia por UUID e confirma tamanho e digest legados. Ela apenas
   instala no volume público as capas vigentes de cápsulas visíveis.
3. Execute `dc run --rm migrate`. A migration recusa remover a informação
   antiga se qualquer capa vigente ou armazenada não tiver uma cópia local
   correspondente. O comando padrão reaplica os grants ao final.
4. Valide o catálogo, as URLs e a prévia administrativa antes de aposentar as
   credenciais legadas. Mantenha os objetos S3 preservados durante a
   verificação. Para reverter o corte de banco, restaure o snapshot e a
   configuração anterior do bucket. A migration é irreversível em SQL
   porque remove os metadados técnicos legados.

A cópia é idempotente para a mesma origem congelada. Substituições publicadas
gravam os arquivos antes de atualizar a referência. Uma publicação inicial
copia ao diretório público depois do commit. Se a cópia pós-commit falhar,
confira o estado efetivo e reenvie a capa após corrigir o volume. As versões
antigas são retidas e não têm reconciliação ou exclusão automática.

Volumes Docker são locais ao host. VPS públicas e administrativas distintas
precisarão de distribuição explicitamente homologada, que pode usar storage
de objetos com cache HTTP ou CDN. A configuração de produção, retenção e
capacidade continuam registradas no backlog.
[OpenAPI](../api/openapi.yaml) · [Backlog técnico](../project/TECHNICAL_REVIEW_BACKLOG.md)

## Verificação da manutenção

Em ambiente descartável, a migration bloqueou o corte sem as cópias.
A importação do SeaweedFS preservou os UUIDs e os bytes de uma capa
publicada e de uma capa de rascunho. Somente a capa publicada foi
copiada para o volume público.

Na rede Docker, o Nginx serviu a imagem com ETag, respondeu 304 à
requisição condicional e manteve o arquivo após a recriação do
container. A verificação da entrega ocorreu com o PostgreSQL parado,
sem acesso ao Rails ou ao S3. O encaminhamento de porta para o host
não estava disponível no ambiente de validação.
