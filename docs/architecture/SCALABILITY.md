# Escalabilidade da Capsule API

A escala vertical aumenta CPU, memória e recursos disponíveis para uma instância. A escala horizontal aumenta as réplicas do Puma ou, independentemente, os consumidores Solid Queue. Réplicas HTTP usam a mesma versão, configuração lógica e PostgreSQL. A API é stateless e dispensa afinidade de sessão, memória compartilhada entre processos e disco de instância para dados persistentes. No Compose DEV, réplicas HTTP e workers podem compartilhar os mesmos dois serviços S3 em rede privada. O número de storages é independente da quantidade de réplicas Rails. [Arquitetura de armazenamento](STORAGE_ARCHITECTURE.md)

## Réplicas internas no DEV

Após construir a imagem, use um projeto Compose isolado para validar a topologia com portas de host dinâmicas.

```sh
docker compose -p capsule-dev-scale -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml run --rm bootstrap
docker compose -p capsule-dev-scale -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml run --rm migrate
docker compose -p capsule-dev-scale -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml up -d --wait --scale app=2 --scale worker=2
docker compose -p capsule-dev-scale -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml ps
docker compose -p capsule-dev-scale -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml port --index 1 app 3000
docker compose -p capsule-dev-scale -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml port --index 2 app 3000
docker compose -p capsule-dev-scale -f compose.yaml -f compose.dev.yaml -f compose.replicas.yaml stop
```

Consulte ambos os health checks em cada porta indicada. Ajuste `3000` nos comandos `port` caso altere `PORT`. A verificação de saúde do worker consulta o heartbeat persistido para seu próprio hostname. Um futuro balanceador usará readiness para admissão e drenagem de tráfego. Replicar processos em um host com um banco compartilhado valida a topologia. Alta disponibilidade e capacidade real exigem redundância e testes de desempenho em requisitos posteriores.

## Conexões e concorrência

Configure o pool da API para comportar as threads de cada processo Puma. Considere como teto para o HTTP número de réplicas × processos Puma por réplica × pool, contando um processo quando `WEB_CONCURRENCY=0`. Para cada consumidor Solid Queue, reserve pelo menos `JOB_THREADS + 2` no pool e conte também o supervisor, o dispatcher e eventuais agendadores. Cada processo tem seu pool. O health check do worker abre um processo Rails curto, que também usa conexão. Reserve margem no limite do PostgreSQL para essas verificações, preparação do banco e administração. O dimensionamento real depende da carga.

Use transações, constraints, idempotência e coordenação no banco quando exigidas pelas operações futuras. Projete retries para efeitos repetidos e rollout com versões que convivam durante a migração. Execute a migração em uma operação controlada antes de iniciar réplicas. A imagem inicia Puma ou Solid Queue sem executar migrações junto com os processos.

## Encerramento e observabilidade

Compose usa init e encaminha TERM ao processo principal. Puma encerra conexões de entrada e drena requisições correntes, com limite de 25 segundos. Solid Queue encaminha TERM aos filhos e aguarda até 20 segundos por padrão. O Compose dá 35 segundos antes de forçar a parada. Ajuste esses prazos em conjunto caso a duração dos trabalhos mude. Logs vão para stdout com request ID para HTTP. PostgreSQL, readiness e o heartbeat dos consumidores oferecem sinais separados de operação.
