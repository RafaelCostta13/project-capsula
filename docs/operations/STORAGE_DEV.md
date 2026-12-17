# Operação do SeaweedFS em DEV

Use Docker Engine com Compose v2.24.4 ou superior. Para a suíte completa, também são necessários Bash, GNU `timeout`, Python 3 e curl no host. A imagem do cliente de testes contém Boto3 e Botocore 1.42.97. O download e a construção iniciais usam internet. O armazenamento local opera na rede interna.

## Configurar e iniciar

```sh
test -e .env || cp .env.example .env
dc_dev() { docker compose -f compose.yaml -f compose.dev.yaml "$@"; }
dc_dev build app storage-primary
dc_dev run --rm bootstrap
dc_dev run --rm migrate
dc_dev up -d --wait
dc_dev ps
```

Use pares distintos e exclusivamente DEV de `STORAGE_PRIMARY_ACCESS_KEY_ID` e `STORAGE_PRIMARY_SECRET_ACCESS_KEY`, e de `STORAGE_SECONDARY_ACCESS_KEY_ID` e `STORAGE_SECONDARY_SECRET_ACCESS_KEY`. Guarde os valores em `.env` ignorado pelo Git. Recrie somente o storage correspondente com `dc_dev up -d --force-recreate --wait storage-primary` ou `storage-secondary` após editar credenciais. O volume é preservado. Use os endpoints internos e as regiões em `.env.example` com SigV4 e endereçamento **path-style**. O cliente de teste usa `us-east-1` nos dois storages e aceita os endpoints internos fixos da composição.

## Criar os buckets privados de teste

```sh
dc_storage() {
  docker compose -f compose.yaml -f compose.dev.yaml -f tests/storage/compose.yaml "$@"
}
dc_storage build storage-test
dc_storage run --rm --no-deps storage-test buckets
```

O comando verifica o bucket `capsule-dev-infrastructure-test` em cada instância e só executa `CreateBucket` em resposta a HTTP 404. A repetição preserva objetos e configuração existentes. Na operação manual, a verificação de saúde é separada dessa validação autenticada.

## Verificar disponibilidade e recuperação

```sh
dc_dev exec -T storage-primary curl -fsS http://127.0.0.1:8333/readyz
dc_dev exec -T storage-secondary curl -fsS http://127.0.0.1:8333/readyz
tests/storage/verify.sh
```

O health check verifica `/readyz` pela mesma interface de rede do S3. A suíte faz gravação e leitura autenticadas, compara SHA-256 e simula perda de cada serviço e dos dois juntos. Cada execução usa projeto Compose, credenciais e chaves de objetos exclusivos. Os volumes descartáveis desse projeto são removidos ao final, inclusive em caso de falha. O workflow Storage DEV pode ser disparado manualmente e roda nas mudanças relevantes à infraestrutura.

Para diagnóstico manual, pare um storage com `dc_dev stop storage-primary` e restabeleça com `dc_dev up -d --wait storage-primary`. O comando `dc_dev ps` mostra o estado. O log de `dc_dev logs storage-primary` informa erros de inicialização ou do filer. Se houver falha de autenticação, verifique o par da instância, o endpoint e path-style. Se houver falha de escrita ou leitura, verifique espaço disponível e a montagem de todo `/data`.

Para encerrar, use `dc_dev stop`. `dc_dev down` remove os containers mantendo os volumes. **`down --volumes` ou `docker volume rm` apagam dados persistentes**, inclusive o PostgreSQL quando o volume dele fizer parte do projeto. Reserve remoção de volumes para ambientes descartáveis que você criou para esse fim.

## Configurar e preparar os buckets Ruby

No Compose DEV, cada família `STORAGE_{PRIMARY,SECONDARY}_*` configura `ENDPOINT`, `REGION`, `BUCKET`, `ACCESS_KEY_ID`, `SECRET_ACCESS_KEY` e `FORCE_PATH_STYLE`. Para os dois endereços internos do SeaweedFS, mantenha path-style ativo. Os limites compartilhados são `STORAGE_CONNECT_TIMEOUT` (inteiro de 1 a 30 segundos, padrão 3), `STORAGE_READ_TIMEOUT` (1 a 120 segundos, padrão 30) e `STORAGE_MAX_ATTEMPTS` (1 a 5 incluindo a inicial, padrão 3). O adaptador usa uma tentativa para escrita.

Após iniciar os storages, execute o preparo explícito. O bucket de objetos Ruby se chama `capsule-dev-objects` por padrão. O procedimento consulta os buckets e cria somente os ausentes, preservando objetos existentes. Aceita apenas os endpoints DEV internos e os nomes autorizados, incluindo os buckets exclusivos da suíte.

```sh
dc_dev up -d --build --wait
dc_dev exec -T app bin/rails storage:prepare_dev
dc_dev exec -T app bin/rails runner '%i[primary secondary].each { |id| puts Storage::Registry.fetch(id).check_connection }'
```

Se a conectividade falhar, confira `dc_dev ps`, o par de credenciais da instância e o preparo dos buckets. `check_connection` consulta o bucket autenticado. Escrita e integridade dependem de seus próprios testes. Após indisponibilidade, restabeleça o serviço e consulte novamente. Um resultado incerto de escrita exige confirmação do estado antes de repetir a operação.

## Testes Ruby

```sh
RAILS_ENV=test docker compose run --rm migrate bundle exec rspec spec/services/storage
tests/storage/verify.sh --ruby
```

Prepare previamente `capsule_test` conforme o README para os testes unitários. A opção `--ruby` mantém a regressão Python e acrescenta gravações concorrentes de app e worker, leitura cruzada entre containers, testes de credenciais, SHA-256, falhas e divergência. A suíte usa buckets descartáveis próprios e remove os volumes do projeto gerado ao terminar. O comando sem opção executa a suíte de infraestrutura do RF002. Consulte o [contrato Ruby](../architecture/STORAGE_INTERFACE.md) para os limites de escrita e leitura.

## Vídeos temporários RF015

Use apenas arquivos sintéticos em DEV e TEST. Configure `STORAGE_TEMPORARY_VIDEOS_ACCESS_KEY_ID` e `STORAGE_TEMPORARY_VIDEOS_SECRET_ACCESS_KEY` com valores distintos do par primário genérico. Aplique a migration e os grants. Reconstrua a imagem do primário e recrie o serviço para carregar a identidade do RF015. O par de vídeo é fornecido ao processo público e ao primário. A identidade recebe as classes `Read` e `Write` apenas para `capsule-dev-temporary-videos`, permitindo HEAD, gravação e remoção de objetos. O SeaweedFS inclui leitura binária na classe que habilita HEAD. Listagem de objetos e gestão do bucket ficam com a operação de infraestrutura.

```sh
dc_dev build storage-primary
dc_dev up -d --wait storage-primary
dc_dev exec -T storage-primary weed shell -master=127.0.0.1:9333 <<'WEED'
s3.bucket.create -name capsule-dev-temporary-videos
WEED
dc_dev up -d --build --wait app
```

O comando de criação usa a interface local do container. Execute-o no preparo inicial do bucket. A identidade pública da aplicação tem acesso somente às operações S3 autorizadas. A administração fica sem credenciais de vídeo. O worker usa uma identidade de leitura própria, descrita a seguir. O Nginx de thumbnails serve volumes distintos. O bucket é exclusivo de DEV e TEST, no primário, e guarda os objetos temporários sem criptografia de aplicação.

O arquivo pode ter até 64 MiB e a requisição reserva mais 64 KiB para o multipart. O Puma em DEV e TEST aplica o limite bruto no transporte. Rejeições do servidor antes do Rails podem retornar HTTP 413 com resposta própria do Puma. Reserve disco temporário para o corpo recebido pelo Puma e a cópia de trabalho de cada upload simultâneo. O arquivo de trabalho usa permissões privadas e é removido ao encerrar a operação. Um encerramento abrupto do processo pode deixar um temporário local no ambiente descartável.

O teste de integração usa o binário sintético da fixture, o banco `capsule_test` preparado e o serviço primário isolado, com ambos os buckets provisionados. Execute no container de teste conectado ao banco e à rede do storage, com `DB_USER=capsule_migrate`, a variável `PUBLIC_DB_PASSWORD` e as duas configurações S3.

```sh
STORAGE_TEMPORARY_VIDEO_INTEGRATION=1 bundle exec rspec spec/integration/storage/deposit_video_s3_spec.rb
```

O prazo de 24 horas retira o vídeo da consulta de metadados. Os objetos expirados continuam ocupando espaço até a implementação da limpeza. Monitore o volume DEV. Os motivos `replaced`, `uncommitted`, `put_unconfirmed` e `commit_unconfirmed` no evento `deposit_video_cleanup` sinalizam resíduos potenciais usando o UUID do vídeo.

Em uma recuperação manual no ambiente descartável, pause a entrada de uploads, aguarde as requisições em andamento e confirme que o primário e o PostgreSQL respondem. Inspecione o bucket pelo acesso local de infraestrutura e compare a chave candidata com as referências do PostgreSQL usando acesso operacional autorizado. Preserve toda chave referenciada, inclusive registros expirados, e toda chave de resultado ainda indeterminado. Para um objeto confirmado como órfão, remova a chave exata e confirme sua ausência usando o inventário do primário. Faça a mesma comparação após uma interrupção abrupta, que pode deixar objetos órfãos sem evento.


## Validação técnica de vídeos RF016

Configure `STORAGE_VIDEO_VALIDATION_ACCESS_KEY_ID` e `STORAGE_VIDEO_VALIDATION_SECRET_ACCESS_KEY` com um par independente dos pares de upload e de objetos genéricos. O override DEV entrega o par ao worker e ao primário. A classe `Read:capsule-dev-temporary-videos` permite GET e HEAD no bucket, enquanto escrita, remoção e listagem exigem outros privilégios. Reconstrua o primário, aplique a migration e os grants e inicie o worker existente.

```sh
dc_dev build worker storage-primary
dc_dev up -d --wait storage-primary
dc_dev run --rm migrate
dc_dev up -d --wait app worker
dc_dev exec -T worker /usr/local/libexec/capsule-ffprobe -version
```

Na versão 0.17.0, o build fixa FFprobe e FFmpeg 7.1.5 e confere o SHA-256 do tarball oficial. O FFprobe usa o protocolo `fd` com os demuxers MOV/MP4 e Matroska/WebM e decodificadores selecionados para identificar características técnicas. O worker confere a assinatura do contêiner, entrega um descritor de arquivo local e executa a inspeção como usuário não privilegiado sob seccomp. O processo recebe ambiente reduzido e termina no limite de tempo. [Distribuição oficial do FFmpeg](https://ffmpeg.org/download.html)

| Configuração | Padrão | Faixa |
| --- | --- | --- |
| `VIDEO_PROBE_TIMEOUT` | 15 s | 1–60 s |
| `VIDEO_PROBE_MEMORY_BYTES` | 268435456 bytes | 16 MiB–1 GiB de espaço de endereçamento |
| `VIDEO_PROBE_OUTPUT_BYTES` | 262144 bytes | 1 KiB–1 MiB somando stdout e stderr |
| `VIDEO_VALIDATION_MAX_BYTES` | 67108864 bytes | 1 byte–64 MiB |
| `VIDEO_VALIDATION_TRANSFER_TIMEOUT` | 150 s | 1–600 s para a transferência completa, além dos timeouts S3 por conexão e leitura |
| `VIDEO_VALIDATION_PROCESSES` | 1 | 1–8 processos, uma validação por processo |

A fila `video_validation` usa um thread por processo. A fila padrão mantém `JOB_THREADS` e `JOB_CONCURRENCY`. Uma falha transitória de leitura S3 recebe uma retentativa após 60 segundos. O worker remove o nome do arquivo local após a leitura e fecha o descritor ao terminar. Uma interrupção abrupta antes desse ponto pode deixar um temporário privado no filesystem descartável. Limpe resíduos no ambiente de teste após confirmar que nenhum worker usa o diretório.

Após interrupção do worker, o Solid Queue marca as execuções abandonadas como falhas ao reconciliar o processo. Quando a fila já tiver encerrado a execução e a tentativa superar a soma dos timeouts de transferência e FFprobe, o titular pode solicitar nova validação via POST. Se a fila ainda mostrar uma execução reclamada, confira o processo e seu heartbeat no Solid Queue e aguarde a reconciliação do supervisor antes de reenviar. Preserve o UUID do objeto, a referência e a data de expiração. Uma substituição usa novo UUID.

`validated` registra a validação técnica inicial. Compatibilidade comercial e aprovação pelo titular pertencem a etapas próprias, assim como criptografia, preservação e selamento. A validação inspeciona metadados e tem alcance limitado para detectar corrupção. A homologação dos limites e parâmetros comerciais permanece pendente. [RF016](../rf/RF016.md)

## Processamento de vídeos RF017

O perfil `video-profile-v1-dev` é comum aos futuros clientes Web, Android e iOS. O processamento começa prioritariamente no dispositivo. A API classifica o original durante a inspeção obrigatória e oferece processamento complementar mediante solicitação do titular. Um original compatível fica intacto, inclusive as tags que já continha. Essa retenção de metadados pessoais exige decisão antes da habilitação comercial.

O perfil exige MP4, H.264 yuv420p, AAC-LC opcional com até dois canais, duração de até 60 segundos, até 30 FPS e resolução codificada até 1920 × 1080 na horizontal ou 1080 × 1920 na vertical. O limite final é 40.000.000 bytes e a entrada segue limitada a 64 MiB. Bitrates de referência de 4,5 Mbps no vídeo e 128 kbps no áudio orientam a codificação. A transcodificação usa CRF 23, preset `fast` e buffer de 9 Mbit. O remux mantém as trilhas selecionadas por stream copy e organiza o MP4 com faststart. O FFprobe valida toda saída de forma independente e admite diferença de duração de até 100 ms, dentro de 60 segundos.

Os codecs de entrada para processamento são H.264, HEVC, VP8 e VP9 no vídeo, e AAC, Opus, Vorbis, MP3, PCM S16LE e PCM S24LE no áudio. HDR, matrizes de orientação fora das rotações suportadas e características essenciais indeterminadas recebem classificação `unsupported`. Para taxas variáveis cujo FFprobe indique cadência acima do limite, o encoder seleciona quadros existentes com espaçamento mínimo e valida novamente a cadência e a duração. Configurações de mídia e formatos reais permanecem em homologação na PD-10 e RT-038.

Configure `STORAGE_VIDEO_PROCESSING_ACCESS_KEY_ID` e `STORAGE_VIDEO_PROCESSING_SECRET_ACCESS_KEY` com par independente. O worker lê originais com a identidade de validação e usa a identidade de processamento para gravar, conferir e compensar candidatos no prefixo `temporary/processed-videos/` do bucket privado de vídeos temporários. O processo público usa a identidade de upload para remover objetos da versão substituída após o commit. O processo administrativo fica fora da rede de storage e sem as credenciais de mídia. Após aplicar a migration e os grants, reconstrua as imagens da API e do primário e recrie API, worker e storage pelo Compose DEV.

A referência inicial é de oito núcleos e 16 GB de RAM. A capacidade depende dos limites do ambiente e do perfil dos arquivos. Use as variáveis abaixo no Compose DEV. Os números são inteiros positivos e configurações fora das faixas aceitas impedem a inicialização.

| Variável a partir de `VIDEO_PROCESSING_` | Inicial | Unidade ou efeito |
| --- | --- | --- |
| `PROCESSES`, `JOB_THREADS` | 1, 1 | Processos e threads de jobs exclusivos da fila `video_processing`. |
| `FFMPEG_THREADS` | 2 | Threads para decodificação, encoders e filtros. Consumo total de CPU também depende dos componentes. |
| `TIMEOUT` | 300 | Segundos de relógio e limite de CPU do processo FFmpeg. |
| `MEMORY_LIMIT` | 2.147.483.648 | Bytes de espaço de endereçamento por processo. |
| `OUTPUT_LIMIT` | 262.144 | Bytes somados de stdout e stderr mantidos durante a execução. |
| `MAX_FILE_BYTES` | 40.000.000 | Limite físico do arquivo de saída, configurável até o teto do perfil. |
| `TEMPORARY_BYTES` | 268.435.456 | Orçamento por tentativa para a soma de original e saída. O worker também verifica espaço livre. |
| `GLOBAL_LIMIT`, `USER_LIMIT` | 100, 3 | Referências pendentes e ativas, limitadas atomicamente no PostgreSQL. Cada depósito tem uma única versão vigente. |
| `ATTEMPTS`, `RETRY_DELAY` | 2, 60 | Total de tentativas por ciclo e segundos até repetir falha transitória confirmada. |
| `REQUEST_INTERVAL`, `EXPIRATION_RESERVE` | 60, 600 | Segundos de intervalo entre solicitações e reserva mínima até a expiração para iniciar. |

`default` e `video_validation` conservam suas próprias configurações. Workers em outro host usam a mesma versão da aplicação e os mesmos PostgreSQL, Solid Queue e storage primário. Cada tentativa usa um temporário privado local. O lançador FFmpeg usa seccomp e Landlock ABI 3 ou superior, exige execução sem privilégios e limita o acesso à entrada por descritor e à saída criada previamente. Um kernel sem esse ABI causa falha de execução. O build estático utiliza `libx264-dev`, `libseccomp-dev` e `pkg-config`. FFmpeg com libx264 usa GPLv2 e FFprobe usa LGPLv2.1 neste build. As licenças acompanham a imagem e precisam passar por revisão jurídica e de distribuição antes da produção. [Orientação jurídica do FFmpeg](https://ffmpeg.org/legal.html)

### Recuperação do processamento

Consulte estado e código normalizado pelo GET do titular. Para `processing_interrupted`, confirme que a execução anterior terminou na fila e aguarde a janela formada por dois timeouts de transferência, dois de inspeção e um de FFmpeg. Solicite novamente enquanto o original estiver vigente e com reserva operacional. O novo ciclo usa o mesmo registro e outro UUID de job. Falhas de codec, timeout de mídia, limite de recursos, perfil, duração ou tamanho exigem investigação do arquivo ou processamento no dispositivo.

Se o PUT ou o commit forem indeterminados, preserve original e candidato. Use a ocorrência normalizada nos logs para localizar o UUID. Compare a referência no PostgreSQL com a chave do candidato no storage pelo procedimento de operação. Confirme que nenhum job ativo pode publicar o objeto antes de compensar uma sobra. Objetos com titularidade incerta exigem verificação manual. Após parada abrupta, confira se há tentativas locais residuais sem processo ativo antes de remover temporários. O fluxo mantém a expiração inicial de 24 horas. O RF018 integra o descarte do original após aprovação explícita. A limpeza periódica continua em RT-037. [RF017](../rf/RF017.md)

## Reprodução e aprovação RF018

O processo público usa a identidade S3 `temporary_videos` existente para ler os originais e resultados confirmados. A mesma identidade conserva as operações de upload, substituição e descarte do original já permitidas. A identidade do worker de validação continua somente leitura. A identidade de processamento continua restrita às chaves de resultado. O processo administrativo permanece fora da rede dos vídeos.

O GET de metadados apresenta o original MP4 compatível ou o resultado confirmado quando há identidade completa. A validação calcula SHA-256 no download de inspeção. O worker calcula o SHA-256 do MP4 final antes do PUT. A chave de resultado inclui um UUID novo por tentativa. Chaves de versões publicadas são exclusivas e não são sobrescritas. A criptografia futura precisa conferir o SHA-256 recuperado com o valor aprovado antes de confirmar a preservação.

A preview oferece GET e HEAD autenticados. Range simples fechado, aberto ou de sufixo resulta em 206. Range inválido ou múltiplo resulta em 200. If-Range confere o ETag forte da versão atual. O cliente deve reiniciar o player se mudar a identidade. Um stream em andamento pode continuar após uma substituição, vinculado à chave que escolheu originalmente. Para media cross-origin em uma origem CORS autorizada, use `crossorigin="use-credentials"`. O corpo é progressivo. `VIDEO_PREVIEW_BUFFER_BYTES` tem default 65536 e intervalo de 1 a 1048576. `VIDEO_PREVIEW_TIMEOUT` tem default 180 segundos e intervalo de 1 a 600. A conexão com S3 usa os timeouts RF003. `VIDEO_PREVIEW_MAX_BYTES` permite reduzir o limite de seleção, cujo default e teto são 40.000.000 bytes do perfil DEV.

A aprovação verifica metadados remotos antes de adquirir os locks da cápsula, do depósito e do vídeo. Uma repetição equivalente retorna a aprovação existente com 200. POST inicial retorna 201 e DELETE idempotente retorna 204. A confirmação do titular é uma declaração explícita. Presença do SHA-256 no banco e HEAD remoto não verificam os bytes atuais do objeto. A retenção do vídeo e o estado `draft` são preservados. A futura integração financeira deve bloquear revogação e substituição sob compromisso financeiro em RT-033.

### Recuperação de registros sintéticos

Aplique a migration e os grants antes de operar. Informe apenas UUIDs de vídeos sintéticos DEV/TEST. Execute uma versão por vez.

1. Para original compatível sem SHA-256, solicite `POST /api/v1/deposits/:deposit_id/video/validation` com a sessão do titular, origem autorizada e CSRF. O worker revalida o objeto e calcula o digest no mesmo download, mantendo o prazo e a classificação que já existiam.
2. Para resultado `processed` legado sem identidade, execute no worker `bin/rails runner 'puts DepositVideos::ProcessedIdentityBackfill.call(ARGV.fetch(0))' <uuid-do-video>`. O runner lê o resultado vigente incrementalmente e deriva o UUID pelo objeto confirmado. `true` indica gravação. `false` indica ineligibilidade ou corrida com outro operador ou com uma substituição.
3. Para `discard_pending`, execute no processo público `bin/rails runner 'puts DepositVideos::OriginalDiscard.new(ARGV.fetch(0)).call' <uuid-do-video>`. A pendência é criada somente junto de uma aprovação de resultado processado. O descarte confere a referência remota de resultado, apaga somente a chave do original daquela versão e confirma ausência antes de registrar `discarded`. Uma resposta indeterminada preserva a pendência. A revogação preserva o resultado e não reativa o original. A rotina periódica continua em RT-037.

A expiração continua em 24 horas. A interpretação de RN-009 aplicada em DEV/TEST descarta o original excedente após aprovação do resultado e está registrada para futura ratificação. Conexões simultâneas, clientes lentos e consumo de largura de banda seguem em RT-039. [RF018](../rf/RF018.md)

## Preservação RF023

O overlay de preservação acrescenta `encrypted_ingest`, `encrypted_primary` e `encrypted_secondary` ao registro de adaptadores RF003. O bucket privado `capsule-dev-encrypted` existe separadamente nos dois storages. As chaves seguem `encrypted/v1/<capsule_uuid>/<deposit_uuid>/<object_uuid>/<attempt_uuid>/<transfer_uuid>.bin`. A criação condicional é usada como proteção adicional, com localizações exclusivas para tentativas de gravação e seleção persistente após leitura integral. O job usa um snapshot anônimo e limitado para vincular a verificação primária ao mesmo arquivo enviado ao secundário. [Operação](ENCRYPTED_STORAGE_DEV.md)

## Verificação de integridade RF024

Sobreponha `compose.integrity-dev.yaml` após `compose.storage-dev.yaml` para validar as cópias e restaurar a redundância de envelopes em DEV/TEST. As credenciais corretivas ficam no perfil de integridade e a escrita fica restrita ao subdiretório `repair`. [Operação RF024](ENCRYPTED_INTEGRITY_DEV.md)
