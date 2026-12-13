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

O build fixa FFprobe 7.1.4 e confere o SHA-256 do tarball oficial. A imagem contém apenas o executável de inspeção para este fluxo. Ele recebe um descritor somente de leitura de arquivo local, aceita apenas o protocolo `fd` e os demuxers MOV/MP4 e Matroska/WebM. O worker ainda verifica a assinatura específica de cada formato. A compilação desabilita rede e decodificadores. O lançador Linux usa seccomp, herda apenas os descritores necessários e roda como usuário não privilegiado. Usa ambiente reduzido e elimina o subprocesso em caso de timeout. [Fonte do FFmpeg 7.1.4](https://ffmpeg.org/releases/ffmpeg-7.1.4.tar.xz)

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
