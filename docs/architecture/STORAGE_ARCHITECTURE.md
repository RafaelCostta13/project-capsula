# Arquitetura de armazenamento DEV

O override `compose.dev.yaml` acrescenta duas instâncias SeaweedFS 4.57. Cada uma executa um processo `weed mini` com master, filer, volume server e serviço S3 próprios. O processo vincula as interfaces ao loopback do container. O encaminhador TCP publica exclusivamente o S3 dentro da rede Docker `storage`. O tráfego S3 usa HTTP na rede privada DEV e autenticação SigV4 com identidades distintas.

| Serviço | Endpoint interno | Volume persistente |
| --- | --- | --- |
| `storage-primary` | `http://storage-primary:8333` | `storage-primary-data` |
| `storage-secondary` | `http://storage-secondary:8333` | `storage-secondary-data` |

O volume de cada serviço cobre todo `/data`, incluindo os arquivos de volume, o estado do master e o banco de metadados do filer em `/data/filerldb2`. Nenhum componente é compartilhado entre as instâncias. A duplicação de objetos no RF002 é feita pela suíte de infraestrutura. A futura orquestração de redundância poderá usar a interface S3 para coordenar gravação e recuperação entre instâncias.

A rede `storage` é interna e os storages participam somente dela. App e worker podem alcançar os endpoints a partir dessa rede. Nenhuma porta dos storages é publicada no host. A composição base mantém API, worker e banco independentes do armazenamento. A imagem Rails e os health checks da API seguem sem dependência de S3.

O processo roda como usuário `seaweed`, com capabilities removidas e sem elevação de privilégios. As interfaces internas ficam em loopback e as credenciais S3 são injetadas por ambiente. Operadores com acesso ao Docker podem inspecionar essas credenciais. As identidades de DEV conseguem criar buckets e manipular objetos para os ensaios. Essas permissões e o transporte HTTP são restritos ao modelo de confiança DEV.

A infraestrutura usa dados exclusivamente sintéticos. A redundância lógica no mesmo host cobre falhas de um serviço. Perda do host ou do disco compartilhado pode atingir as duas cópias. Backup, redundância física, staging, produção e fornecedores externos seguem sob decisões posteriores.

[Guia oficial de weed mini](https://github.com/seaweedfs/seaweedfs/wiki/Quick-Start-with-weed-mini) · [Release 4.57](https://github.com/seaweedfs/seaweedfs/releases/tag/4.57)

## Integração da Capsule API

O RF003 permite que código interno de app e worker obtenha um serviço por `Storage::Registry.fetch`. Cada resolução constrói um cliente AWS SDK S3 com configuração e credenciais da instância escolhida. O adaptador encapsula SDK e transporte, e a interface trabalha com metadados Ruby e SHA-256 incremental. Os processos podem operar concorrentemente sobre os dois storages a partir da mesma rede, sem instância proprietária de um objeto ou estado comercial local. O Compose base inicializa sem configuração S3. As verificações globais de saúde continuam independentes do storage. [Contrato Ruby](STORAGE_INTERFACE.md)
