# Provisionamento de Capsule Keys em DEV

Use material sintético em DEV e TEST. Gere cada arquivo separadamente, em
uma máquina confiável, com o diretório protegido e fora do checkout.

```bash
umask 077
bin/generate-capsule-secret /caminho/privado/capsule-kek
bin/generate-capsule-secret /caminho/privado/capsule-key-identity
```

Cada execução usa o CSPRNG do sistema, grava exatamente 32 bytes binários em
modo `0600` e falha se o caminho já existir. Após transferir os arquivos
por canal administrativo seguro, instale-os como arquivos regulares do UID
efetivo do processo leitor com modo `0400` ou `0600`. O container usa UID
10001. Ajuste o proprietário no host ou no compartilhamento do Docker e
monte os dois arquivos somente para leitura. Para TEST, gere ambos os
arquivos novamente e use o banco próprio. Preserve o rótulo sintético da
MASTER correspondente à associação histórica.

## Ativação explícita

Configure os caminhos absolutos `CAPSULE_KEK_FILE` e
`CAPSULE_KEY_IDENTITY_SECRET_FILE` e um `CAPSULE_KEK_ID` de 1 a 64
caracteres ASCII, iniciado por letra ou dígito, com letras, dígitos, pontos,
sublinhados e hífens. O ID é um rótulo administrativo. Configure uma senha
PostgreSQL independente em `CUSTODY_DB_PASSWORD` e execute o bootstrap e
as migrations do ambiente DEV. O bootstrap mantém o papel sem login
quando a senha de custódia está vazia.

Prepare a imagem atual da API com o procedimento DEV do repositório. Inclua
`compose.admin-dev.yaml` e `compose.custody-dev.yaml` na mesma composição.
Inicialize a continuidade uma única vez usando a credencial estrutural
`capsule_migrate`, com os arquivos montados e `CAPSULE_CRYPTO_ENVIRONMENT=DEV`.
Forneça `DB_PASSWORD` pelo ambiente protegido da operação.

```bash
docker compose -f compose.yaml -f compose.admin-dev.yaml -f compose.custody-dev.yaml \
  --profile admin --profile custody run --rm --no-deps \
  -e DB_USER=capsule_migrate -e DB_PASSWORD api-custody \
  bin/rails runner bin/initialize-capsule-custody.rb

docker compose -f compose.yaml -f compose.admin-dev.yaml -f compose.custody-dev.yaml \
  --profile admin --profile custody up -d api-internal api-custody
```

Use o mesmo hostname nos dois endpoints DEV para compartilhar o cookie
host-only, com as portas configuradas separadamente. A montagem é exclusiva
de `api-custody`. A consulta de estado funciona sem os arquivos. Se os
segredos ficarem indisponíveis, restaure os arquivos originais e confira o
estado persistido. A inicialização recusa uma custódia existente. Startup,
migrations e workers jamais geram segredos de substituição.

## Solicitação secreta v1

1. Consulte ou exporte o JSON RF008 no processo administrativo.
2. Importe os parâmetros no Key Manager offline, selecione a MASTER sintética
   da associação e derive a Capsule Key. Prefira input manual no cliente
   administrativo autorizado. Preserve os zeros iniciais.
3. Envie os sete campos originais do RF008 e `capsule_key` como string de
   64 caracteres hexadecimais minúsculos. O objeto JSON fechado usa UTF-8 sem
   BOM e até 4096 bytes. Um arquivo secreto de importação, se necessário,
   contém exatamente esse objeto. Mantenha-o em armazenamento local protegido
   e com acesso restrito.
4. Com uma sessão de `capsule_publisher` com MFA, solicite
   `POST /api/v1/admin/auth/proofs` com senha atual, TOTP, finalidade
   `capsule_key_provision` e `capsule_uuid`. Use a prova no cabeçalho
   `X-Admin-Authorization` do `POST /api/v1/admin/capsules/{id}/crypto/key`
   no processo de custódia. Envie a origem autorizada e o CSRF da sessão.
5. Consulte `GET /api/v1/admin/capsules/{id}/crypto/key/status` na API
   administrativa. O estado inicial após o cadastro é
   `provisioned_unconfirmed`. Uma repetição requer nova prova.

Um futuro navegador administrativo autorizado poderá processar a chave
temporariamente. Evite armazenamento Web, autocomplete, clipboard, gravação
de sessão, telemetria e cache. Use a fronteira administrativa privada e TLS
quando sair do loopback. Configure proxies para omitir corpo, argumentos de
URL, cookies e cabeçalhos de autorização. Na custódia, mantenha `PUMA_DEBUG`
desativado. O limite de transporte de 8192 bytes evita o spool de corpos
grandes para arquivos temporários, e a API aceita JSON de até 4096 bytes.
Acima do limite de transporte, o próprio Puma retorna 413 antes do Rack.
Desative dumps de memória, restrinja
depuradores e diagnósticos privilegiados e use swap desativado ou protegido.
Ruby e OpenSSL podem manter cópias em memória. O comprometimento integral do
processo de custódia pode expor os segredos disponíveis a ele.
[Contrato HTTP](../api/admin.openapi.yaml)

## Backup e recuperação

- Preserve a MASTER em backup físico offline conforme o procedimento do
  Key Manager. A política de localidades, cópias, retenção e sucessão permanece
  pendente.
- Faça backups offline protegidos da KEK e do segredo de identidade. Identifique
  ambiente e KEK ID. Mantenha ambos fora dos backups convencionais do banco.
- O backup PostgreSQL contém ciphertext, HMACs e estado de continuidade.
  Proteja-o conforme a política de backup da aplicação.
- Preserve também os parâmetros históricos RF019 e sua associação exata.
- Restaure a KEK, o segredo de identidade, o mesmo ID, o banco e os parâmetros
  correspondentes e verifique uma recuperação interna controlada. Uma
  indisponibilidade ou divergência deve interromper o provisionamento.
- A perda definitiva da KEK exigirá reconstrução controlada offline pela MASTER,
  confirmação independente, reencapsulamento e preservação das identidades e do
  histórico de nonces. O RF020 não autoriza uso operacional após restauração.
  A política de recuperação e a continuidade de nonces dependem de decisão
  própria. [Custódia](../crypto/CAPSULE_KEY_CUSTODY.md)
