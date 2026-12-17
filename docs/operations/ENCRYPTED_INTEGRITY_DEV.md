# Integridade e recuperação de envelopes em DEV e TEST

O processo `worker-integrity` acompanha as cópias de envelopes em `redundant_verified`. Cada verificação e recuperação usa o comprimento e o SHA-256 imutáveis registrados pelo RF023. A verificação lê ciphertext. A recuperação transfere um snapshot anônimo de ciphertext e confirma o candidato por releitura integral.

## Preparação

Use uma composição descartável com dados, chaves e credenciais sintéticos. Acrescente `compose.integrity-dev.yaml` após `compose.storage-dev.yaml` na composição documentada para o RF023. Defina `INTEGRITY_DB_PASSWORD` e os pares `STORAGE_ENCRYPTED_REPAIR_PRIMARY_*` e `STORAGE_ENCRYPTED_REPAIR_SECONDARY_*` no ambiente do Compose. Cada par S3 deve ser distinto dos demais pares do seu endpoint.

1. Execute `bootstrap` e `migrate` pelos serviços de operações. Aplique a lista de privilégios após a migration. Atualize os processos API e os workers antes de habilitar o perfil de integridade. A versão RF023 bloqueia conservadoramente algumas edições administrativas ao encontrar um schema mais novo. O agendamento inclui réplicas existentes com dispersão inicial de até uma hora.
2. Atualize as imagens com o código e a configuração do SeaweedFS. Execute o perfil `preservation-setup` com o serviço `setup-encrypted-storage`. A preparação comprova criação condicional e negação de exclusão para o escritor corretivo. Também verifica que o escritor corretivo recebe 403 ao tentar gravar no namespace original.
3. Inicie `worker-storage` e `worker-integrity` com os perfis `preservation` e `integrity`. O último consome somente as filas `encrypted_integrity_schedule` e `encrypted_integrity`. Os jobs de existência, integridade e reparo recebem somente o UUID da réplica. Confira `last_scheduler_at` no endpoint privado após o primeiro ciclo.

[Preparação do RF023](ENCRYPTED_STORAGE_DEV.md) · [Privilégios PostgreSQL](../database/POSTGRESQL_ACCESS.md)

## Frequência e limites

| Variável | Padrão DEV | Uso |
| --- | ---: | --- |
| `INTEGRITY_SCHEDULE_SECONDS` | 60 s | Disparo recorrente Solid Queue. |
| `INTEGRITY_EXISTENCE_SECONDS` | 86.400 s | Intervalo máximo para HEAD. |
| `INTEGRITY_INTEGRAL_SECONDS` | 2.592.000 s | Intervalo máximo de evidência integral. |
| `INTEGRITY_TRANSIENT_SECONDS` | 60 s | Base dos intervalos crescentes e contenção S3. |
| `INTEGRITY_REASSESSMENT_SECONDS` | 3.600 s | Reavaliação após o terceiro erro ou falha de autorização. |
| `INTEGRITY_BATCH` | 25 | Limite de seleção e de jobs de dados pendentes no perfil. |

A configuração exige `agendador ≤ existência ≤ integral` e `agendador ≤ transitória ≤ reavaliação`. Os intervalos periódicos têm dispersão determinística de até 10% antes do vencimento. O agendador reserva capacidade para verificações comuns, prioriza incidentes e reparos em parte do lote e pula réplicas com lease ou despacho ativos. Uma pausa de storage suspende temporariamente novos trabalhos naquele papel. A reavaliação usa jobs vencidos em lotes e reabre o circuito após observação conclusiva do serviço. Autorização recusada recebe o intervalo de reavaliação integral.

Há um processo de trabalho de dados e um de agendamento. A lease tem dez minutos. A operação de I/O tem limite de dois minutos e o SDK usa timeouts de conexão/leitura e uma tentativa. O adaptador limita objetos ao teto RF023 de 1 GiB + 83 bytes. Durante o cálculo do digest, o worker mantém somente os blocos retornados pelo SDK. Durante o reparo, um snapshot anônimo contém até o tamanho esperado em `/tmp`, limitado a 1.152 MiB no perfil Compose. O limite de concorrência e o teto por operação devem ser considerados juntos ao variar o número de instâncias em ensaios.

## Diagnóstico e recuperação

- **HEAD existente** indica acesso e tamanho reportado. O serviço apenas atualiza o timestamp de existência. Uma divergência de tamanho ou um 404 de HEAD exige GET para conclusão. A ausência requer confirmação explícita de objeto ausente. Respostas de autorização, timeout, leitura interrompida e indisponibilidade geram resultado inconclusivo.
- **GET integral** conta os bytes efetivamente recebidos e calcula SHA-256. Uma leitura conclusiva pode ser `healthy`, `missing` ou `corrupted`. O último resultado conclusivo fica registrado se o resultado mais recente for `unavailable`. Uma cópia sem verificação integral aplicável começa em `verification_pending`.
- **Reparo automático** usa a outra cópia como fonte e verifica integralmente os bytes do snapshot. O destino recebe uma nova localização `encrypted/v1/<capsule>/<deposit>/<object>/<attempt>/repair/<transfer>.bin` com PUT condicional. O trabalhador verifica o destino e confirma uma nova seleção em transação. Os locais antigos e candidatos incertos continuam identificáveis. A repetição tenta reconciliar até os três candidatos mais recentes para a seleção afetada antes de emitir outro PUT.
- **Falhas** geram incidentes deduplicados pelo envelope ou papel de storage. Cada incidente guarda o código sanitizado, a gravidade e as ocorrências. Um GET íntegro resolve incidentes de cópia e uma observação conclusiva de acesso resolve incidentes do papel de storage. Uma reavaliação em que nenhuma fonte pode ser confirmada mantém alerta de alta prioridade. A exposição ao titular continua vinculada à RN-017 e a um requisito próprio.

A saúde do envelope usa esta precedência. Duas cópias com evidência integral recente e storage disponível geram `healthy`. Uma cópia nessas condições e outra aguardando reparo geram `recovery_required`. Uma fonte recente com outra condição degradada gera `degraded`. Na ausência de fonte recente, evidência conclusiva de perda ou corrupção gera `critical`. As demais combinações geram `unknown`, inclusive duas indisponibilidades sem evidência de perda. O indicador de storage passa a `unknown` quando a última observação envelhece. `redundant_verified` registra o marco do RF023. O estado comercial continua independente.

## Administração

Use a entrada privada com uma sessão administrativa MFA e a permissão `storage.integrity.read`, atribuída ao papel `capsule_publisher` em DEV e TEST.

- `GET /api/v1/admin/storage/health` retorna disponibilidade observada, contagens, horário da coleta e da última execução. As métricas são coletadas a cada cinco minutos e marcadas como desatualizadas se a coleta envelhece ou o agendador atrasa. Antes da primeira coleta, `indicators` é nulo.
- `GET /api/v1/admin/storage/incidents` oferece filtro por `state`, `category`, `severity` e `storage_role`. Passe `next_cursor` como `cursor` para a página seguinte e preserve os filtros. O limite é de 1 a 100.
- `GET /api/v1/admin/storage/incidents/:id` retorna o incidente e seu histórico resumido. As projeções omitem localizações S3, credenciais, digests e material de custódia.

[OpenAPI administrativo](../api/admin.openapi.yaml)

## Jornada sintética e limites

Com os rascunhos e a autoridade RF021 descartáveis preparados, use a fixture de vídeo aprovada do RF022 e o modo `produce` do roteiro RF023 para alimentar a replicação. `tests/storage/rf024_journey.rb` fornece os modos `wait`, `damage`, `remove-plaintext`, `verify`, `probe` e `compete`. `damage` e `remove-plaintext` usam exclusivamente o preparo do ensaio e alteram objetos sintéticos. `verify` usa uma Capsule Key sintética exclusivamente no processo de teste. `compete` usa duas conexões PostgreSQL com o worker agendado pausado e a verificação ou o reparo vencido. Consulte os totais da autoridade antes e depois com o modo `nonces` do roteiro RF023.

A migração pode ser revertida antes de registrar incidentes ou candidatos corretivos. A partir desse ponto, a reversão é bloqueada para preservar evidências e os vínculos com o namespace corretivo. A integração futura de exclusão definitiva deverá suspender e cercar os trabalhos em andamento antes de remover todas as localizações, inclusive candidatos cujo PUT ficou incerto.

Os dois SeaweedFS exercitam falhas lógicas. Frequência definitiva, custos, capacidade, storage frio, imutabilidade física, limpeza de candidatos e recuperação de desastre permanecem em homologação.

[Relatório RF024](../rf/RF024.md) · [ADR-016](../adr/ADR-016-integridade-e-recuperacao-corretiva.md)
