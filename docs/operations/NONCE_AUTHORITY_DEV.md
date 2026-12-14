# Autoridade de nonces em DEV e TEST

Use um projeto Compose, um volume, um PostgreSQL e credenciais próprios por
ambiente. O exemplo DEV usa `capsule_nonces_development` e
`NONCE_AUTHORITY_ENVIRONMENT=DEV`. Em TEST, configure o projeto e os volumes
separadamente, `RAILS_ENV=test`, banco `capsule_nonces_test`, valor `TEST`
para o ambiente da autoridade e novos arquivos de custódia e credenciais.
A associação RF019 continua usando a codificação criptográfica DEV nos
dois ambientes locais.

Configure `NONCE_AUTHORITY_ID` e `NONCE_AUTHORITY_EPOCH` como UUIDs v4
gerados separadamente. Registre-os fora dos backups da autoridade. Use
`NONCE_POLICY_VERSION=1` e senhas próprias para o bootstrap e os quatro
papéis. O nome, host, porta, credencial e ambiente da autoridade são
independentes do banco primário. A aplicação administrativa usa apenas
`NONCE_READ_PASSWORD`. A autoridade roda na rede privada sem porta
publicada e sem montagem de segredos criptográficos.

Use as sobreposições `compose.admin-dev.yaml`, `compose.custody-dev.yaml`
e `compose.nonces-dev.yaml` junto a `compose.yaml`. A seguir,
`compose_nonce` representa a mesma composição e seus perfis.

```bash
compose_nonce() {
  docker compose -f compose.yaml -f compose.admin-dev.yaml \
    -f compose.custody-dev.yaml -f compose.nonces-dev.yaml \
    --profile admin --profile custody --profile nonces "$@"
}

compose_nonce run --rm nonce-bootstrap
NONCE_DB_PASSWORD="$NONCE_MIGRATE_PASSWORD" compose_nonce run --rm -e NONCE_DB_PASSWORD \
  nonce-operations bin/rails db:nonce_migrate
```

## Inicialização sintética

Prepare primeiro o RF020 em um banco primário separado. O processo CLI
`nonce-operations` usa a credencial da custódia primária para validar a
identidade e, na autoridade, somente a credencial apropriada a cada comando.
Passe a senha da autoridade pelo ambiente protegido.

1. Declare a autoridade recém-criada para um conjunto novo de chaves
   sintéticas. Faça uma única vez `bin/rails runner bin/manage-nonce-authority.rb bootstrap --new-synthetic-authority`
   com a senha estrutural. O bootstrap vincula a continuidade do segredo de
   identidade do RF020 e mantém a autoridade suspensa.
2. Use a credencial de operador. Rode `bin/rails runner bin/manage-nonce-authority.rb suspend` e guarde o checkpoint emitido externamente. Em banco
   inicial, o conjunto de sequências está vazio. Após verificar os vínculos
   e a continuidade, rode `bin/rails runner bin/manage-nonce-authority.rb resume NOVA_EPOCA CHECKPOINT --continuity-verified`. Atualize a época da
   configuração dos clientes autorizados com o novo UUID, preservando o
   identificador da autoridade.
3. Derive e cadastre uma chave com material sintético exclusivo do ambiente.
   Verifique a procedência da chave e a ausência de uso anterior na API,
   laboratório, snapshots e sistemas externos. O estado ausente no banco
   por si só não constitui essa evidência.
4. Com a credencial de operador, execute `bin/rails runner bin/manage-nonce-authority.rb initialize-key UUID --new-synthetic-key`. A
   declaração explícita registra a responsabilidade do operador pela
   evidência de ausência de uso. A operação confere os parâmetros RF019,
   o unwrap RF020 e a identidade efetiva. Repetir o cadastro preserva
   os totais e a associação existentes.
5. Execute ensaios com o serviço CLI `nonce-validation`, passando
   `NONCE_DB_PASSWORD` com a credencial de reserva apenas para a execução.
   Esse serviço possui conexão para as referências do primário e sem
   montagem da KEK ou do segredo de identidade. O processo de custódia HTTP
   e os workers de mídia ficam sem a credencial de reserva.

## Manutenção, restore e perdas

- **Suspensão planejada.** Rode `suspend` na autoridade original.
  A trava global aguarda as transações de reserva já em andamento.
  Registre o checkpoint externo e o UUID da época junto à identificação do
  volume e ao registro de manutenção. Pare clientes capazes de reservar,
  interrompa conexões antigas, revogue ou troque credenciais e descarte as
  reservas em memória. A futura cifra deverá receber fencing próprio.
- **Somente o principal restaurado.** Restaure o primário separadamente.
  Mantenha a autoridade original intacta. Compare os parâmetros RF019 e
  o material RF020 recuperado com todas as identidades da autoridade.
  Retome explicitamente com o checkpoint externo da suspensão e uma nova
  época. Totais na autoridade incluem reservas sem envelope.
- **Indisponibilidade temporária.** Interrompa clientes e confirme a
  identidade e a continuidade da mesma autoridade. Cada cliente descarta
  a reserva incerta. Um reinício do servidor invalida sua ativação de escrita.
  Se houve interrupção sem reinício, suspenda e reconcilie antes de criar
  novas sessões autorizadas. O sistema não detecta automaticamente todo
  corte de rede.
- **Continuidade perdida.** Execute `read-only` na autoridade ainda acessível
  para fechar a escrita de forma terminal. Mantenha o acesso à chave histórica
  para a futura leitura de envelopes. Um snapshot antigo, os maiores nonces
  observados e as contagens de objetos não constituem prova de continuidade.
- **Cópia ou failover.** Mantenha a cópia em rede isolada, com credenciais
  distintas e fora dos endpoints configurados por clientes. Nenhum processo
  promove uma cópia. O UUID e o estado copiado não comprovam continuidade.
  Use um checkpoint obtido da autoridade íntegra antes da manutenção e
  valide os totais e o histórico independentemente. Fencing de produção
  e prova contra perda física são condições anteriores ao uso real.

A operação `resume` exige estado suspenso, uma época diferente, custódia
válida e checkpoint correspondente ao estado completo dos contadores.
A consulta administrativa usa somente o papel de leitura.
A função de reserva exige `fsync`, `full_page_writes` e
`synchronous_commit` ligados. A confirmação em DEV cobre o WAL local do
volume e o domínio físico do host. O backup convencional do primário
exclui a autoridade. Gere backups independentes da autoridade para
recuperação e investigação, guardando-os junto da evidência de
continuidade em domínio independente. A perda de qualquer informação
necessária para demonstrar que o checkpoint cobre **todas** as reservas
exige bloqueio das escritas.

[Política de nonces](../crypto/NONCE_MANAGEMENT.md) · [PD-09 e PD-21](../project/PENDING_DECISIONS.md) · [RT-016](../project/TECHNICAL_REVIEW_BACKLOG.md)
