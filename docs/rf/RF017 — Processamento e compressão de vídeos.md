# RF017 — Processamento e compressão de vídeos

## 1. Objetivo

Implementar o processamento assíncrono de vídeos
temporários no servidor, utilizando FFmpeg.

A implementação deverá:

- Identificar vídeos que já atendem ao perfil técnico.
- Preservar vídeos compatíveis sem recompressão.
- Identificar vídeos que necessitam somente de remux.
- Identificar vídeos que necessitam de transcodificação.
- Permitir processamento mediante solicitação do titular.
- Gerenciar a capacidade de processamento por filas.
- Validar independentemente os arquivos resultantes.
- Preparar a API para integração futura com Web,
  Android e iOS.

Versão da aplicação: 0.17.0.
Versão OpenAPI: 1.10.0.

## 2. Referências obrigatórias

Consultar:

- AGENTS.md
- PROJECT_SPECIFICATION.md
- ARCHITECTURE.md
- BUSINESS_RULES.md
- SECURITY.md
- PENDING_DECISIONS.md
- RF003 — Abstração de armazenamento.
- RF014 — Depósitos individuais.
- RF015 — Recebimento e armazenamento temporário.
- RF016 — Validação técnica de vídeos.

Considerar especialmente:

- RN-006 — Características dos vídeos.
- RN-007 — Validação técnica.
- RN-008 — Aprovação pelo titular.
- RN-009 — Retenção temporária.
- RN-010 — Preservação e selamento.
- RN-023 — Privacidade.

Preservar:

- PD-10 — Parâmetros definitivos de vídeo.
- RT-037 — Limpeza automática de vídeos temporários.
- RT-038 — Homologação de recursos e formatos.

## 3. Arquitetura e responsabilidades

O processamento prioritário ocorrerá:

1. No navegador, para a aplicação Web.
2. No próprio dispositivo, para o futuro Android.
3. No próprio dispositivo, para o futuro iOS.

O processamento no servidor será uma alternativa
quando o dispositivo não conseguir produzir um vídeo
compatível com o perfil técnico vigente.

A API deverá validar independentemente todos os vídeos,
inclusive aqueles processados pelos aplicativos clientes.

Não confiar em declarações de compatibilidade
enviadas pelos clientes.

Não executar FFmpeg automaticamente após upload.

O processamento no servidor deverá ser solicitado
explicitamente pelo titular.

A implementação dos aplicativos Web, Android e iOS
não faz parte deste RF.

## 4. Infraestrutura

Considerar como referência inicial:

- Processador de 8 núcleos.
- Memória RAM de 16 GB.
- PostgreSQL.
- Rails API.
- Solid Queue.
- SeaweedFS.
- Docker.
- FFmpeg e FFprobe.

A aplicação não deverá depender obrigatoriamente
dessa configuração física.

Os parâmetros de processamento deverão ser
configuráveis por ambiente.

Permitir aumento ou redução da quantidade de workers
sem alteração do código-fonte.

Não introduzir:

- Redis.
- Sidekiq.
- Kubernetes.
- Microsserviços.
- Serviços externos de processamento.
- Gerenciadores distribuídos de recursos.
- Dependência obrigatória de GPU.

Reutilizar a arquitetura existente.

## 5. Perfil técnico versionado

Criar um perfil técnico de vídeo versionado.

Identificador inicial:

video-profile-v1-dev

O perfil será uma configuração versionada no código.

Não criar tabelas administrativas para gerenciamento
de perfis neste RF.

Utilizar como referência os parâmetros experimentais
registrados na documentação oficial do projeto.

### 5.1 Parâmetros provisórios

| Parâmetro | Valor |
| --- | --- |
| Contêiner final | MP4 |
| Codec de vídeo | H.264 |
| Formato de pixels | yuv420p |
| Codec de áudio | AAC-LC, quando houver áudio |
| Duração máxima | 60 segundos |
| Resolução horizontal máxima | 1920 x 1080 |
| Resolução vertical máxima | 1080 x 1920 |
| FPS máximo | 30 |
| Bitrate de vídeo de referência | 4.500.000 bps |
| Bitrate de áudio de referência | 128.000 bps |
| Canais de áudio máximos | 2 |
| Tamanho final máximo | 40.000.000 bytes |
| Tamanho máximo de entrada na API | 67.108.864 bytes |
| Ampliação artificial da resolução | Proibida |
| Ampliação artificial do FPS | Proibida |
| Disponibilidade | DEV e TEST |

O limite final de 40 MB utiliza unidade decimal.

O limite de entrada de 64 MiB permanece conforme RF015.

A referência experimental de originais de até 500 MB
não deverá ser implementada neste RF.

Vídeos superiores ao limite atual deverão ser
processados previamente no dispositivo do usuário.

### 5.2 Regras do perfil

O perfil deverá ser imutável por identificador.

Alterações futuras nos parâmetros técnicos deverão
resultar em uma nova versão do perfil.

Não modificar silenciosamente o significado
de um perfil já utilizado.

Persistir a identificação do perfil utilizado
na classificação e no resultado do processamento.

Não implementar recompressão de vídeos antigos
em função de atualização futura de perfil.

Não considerar a PD-10 resolvida.

## 6. Classificação de compatibilidade

Ampliar a validação técnica do RF016 para determinar
a compatibilidade com o perfil de vídeo vigente.

A classificação deverá ocorrer após a validação
técnica inicial bem-sucedida.

Não executar uma segunda inspeção FFprobe sobre
o mesmo arquivo apenas para extrair informações
que poderiam ser obtidas na inspeção existente.

Classificações:

| Classificação | Descrição |
| --- | --- |
| compatible | Arquivo atende ao perfil técnico |
| remux_required | Pode atender ao perfil sem recodificar trilhas |
| transcoding_required | Necessita recodificação de vídeo ou áudio |
| unsupported | Não existe processamento suportado neste RF |

Vídeos rejeitados pelo RF016 não deverão receber
autorização para processamento.

### 6.1 Compatible

Classificar como compatible quando:

- Contêiner MP4 identificado corretamente.
- Codec de vídeo H.264.
- Formato de pixels yuv420p.
- Duração positiva e menor ou igual a 60 segundos.
- Resolução dentro dos limites do perfil.
- FPS determinável e dentro do limite.
- Áudio ausente ou AAC-LC compatível.
- No máximo dois canais de áudio.
- Tamanho final dentro do limite estabelecido.
- Orientação e características técnicas suportadas.
- Ausência de trilhas adicionais incompatíveis.

Não utilizar o bitrate de referência como motivo
isolado para recomprimir um arquivo compatível
que esteja dentro do limite final de tamanho.

Um vídeo compatible:

- Não deverá entrar na fila de processamento.
- Não deverá ser copiado para um novo objeto S3.
- Não deverá ser recodificado.
- Deverá preservar exatamente os bytes recebidos.

### 6.2 Remux required

Classificar como remux_required quando todas
as trilhas selecionadas puderem ser preservadas
sem recodificação e a incompatibilidade puder
ser resolvida por alteração do contêiner,
organização ou seleção das trilhas.

Exemplos:

- MOV com trilha H.264 e áudio AAC-LC compatíveis.
- Arquivo com trilhas auxiliares dispensáveis.
- Contêiner que necessita normalização.

O remux deverá utilizar stream copy.

Não recodificar trilhas compatíveis desnecessariamente.

### 6.3 Transcoding required

Classificar como transcoding_required quando
for necessário alterar:

- Codec de vídeo.
- Codec de áudio.
- Formato de pixels.
- Resolução.
- FPS.
- Quantidade de canais de áudio.
- Tamanho final.

Recodificar somente as trilhas que necessitam
de transformação, quando tecnicamente possível.

Exemplo:

Vídeo H.264 compatível com áudio incompatível
deverá preservar a trilha de vídeo quando possível
e recodificar somente a trilha de áudio.

### 6.4 Unsupported

Classificar como unsupported quando:

- O codec de entrada não possuir decodificador
  suportado pela distribuição FFmpeg utilizada.
- A orientação ou formato exigir tratamento
  não suportado com segurança.
- O arquivo possuir características incompatíveis
  com as capacidades implementadas.
- Informações essenciais não forem determináveis
  e não existir conversão segura prevista.

Não tentar processar arquivos unsupported.

Orientar o cliente por código de erro normalizado
a utilizar outro arquivo ou processamento local.

## 7. Metadados adicionais

Ampliar a inspeção do RF016 somente com os campos
necessários à classificação e ao processamento.

Incluir quando disponíveis:

- Formato de pixels.
- Perfil do codec de áudio.
- Quantidade de canais de áudio.
- Bitrate de vídeo.
- Bitrate de áudio.
- Orientação ou rotação.
- Proporção de pixels.
- Informações técnicas de cor.
- Identificação das trilhas principais.

Não persistir:

- Resposta JSON completa do FFprobe.
- Localização GPS.
- Identificação do dispositivo.
- Informações de autoria.
- Comentários ou tags pessoais.

Não armazenar metadados sem utilidade para
o fluxo de mídia.

Utilizar tipos e limites físicos adequados
no PostgreSQL.

## 8. Modelagem de persistência

Preservar deposit_videos como referência vigente
do vídeo recebido pelo usuário.

Adicionar à entidade existente:

| Campo | Tipo |
| --- | --- |
| video_profile | String |
| compatibility_status | String |
| compatibility_error_code | String |

Os campos poderão permanecer nulos enquanto
a validação inicial não estiver concluída.

Criar uma entidade DepositVideoProcessing.

A entidade representa o processamento associado
à versão vigente de um vídeo original.

Estrutura mínima:

| Campo | Tipo | Nullable |
| --- | --- | --- |
| id | UUID | Não |
| deposit_video_id | UUID | Não |
| video_profile | String | Não |
| operation | String | Não |
| status | String | Não |
| output_storage_key | String | Sim |
| output_byte_size | Bigint | Sim |
| output_content_type | String | Sim |
| output_duration_ms | Bigint | Sim |
| output_width | Integer | Sim |
| output_height | Integer | Sim |
| output_video_codec | String | Sim |
| output_audio_codec | String | Sim |
| output_frame_rate | Decimal | Sim |
| processing_error_code | String | Sim |
| processing_job_id | String | Sim |
| attempt_count | Integer | Não |
| requested_at | Timestamp | Não |
| started_at | Timestamp | Sim |
| completed_at | Timestamp | Sim |
| created_at | Timestamp | Não |
| updated_at | Timestamp | Não |

Utilizar UUID v4 gerado pelo servidor.

Utilizar uma única referência de processamento
por versão de DepositVideo.

Não criar histórico permanente de tentativas.

Novas tentativas deverão reutilizar a entidade
de processamento existente, com novo identificador
de ciclo de execução.

Aplicar:

- Foreign keys.
- Índice único para deposit_video_id.
- Índice único para output_storage_key, quando presente.
- CHECKs de operação.
- CHECKs de estado.
- CHECKs de tamanho e duração do resultado.
- CHECKs de consistência dos metadados de sucesso.

Não criar tabelas de progresso por frame,
histórico de logs ou métricas de processamento.

A substituição do original deverá remover
transacionalmente sua referência de processamento,
preservando a FK restritiva e coordenando a limpeza
segura dos objetos após o commit.

Não permitir exclusão em cascata que contorne
a lógica de limpeza do storage.

## 9. Estados do processamento

Utilizar estados independentes dos estados
de validação do RF016.

| Estado | Descrição |
| --- | --- |
| queued | Processamento solicitado e enfileirado |
| processing | Operação FFmpeg em execução |
| processed | Resultado armazenado e validado |
| processing_failed | Falha operacional ou técnica |
| cancelled | Execução cancelada antes da publicação do resultado |

Transições permitidas:

queued -> processing
queued -> cancelled
processing -> processed
processing -> processing_failed
processing -> cancelled
processing_failed -> queued
cancelled -> queued

As duas últimas transições somente poderão ocorrer
quando o vídeo original continuar vigente,
válido e não expirado.

O processamento não deverá modificar
o estado draft do depósito.

O estado validated do RF016 continua representando
somente a validação técnica inicial.

O estado processed não representa aprovação
pelo titular ou autorização de pagamento.

## 10. Fila de processamento

Utilizar Solid Queue.

Criar a fila:

video_processing

Nome de referência do job:

ProcessDepositVideoJob

O job deverá receber somente o UUID
de DepositVideoProcessing.

Não incluir nos argumentos:

- Arquivos binários.
- Credenciais.
- Chaves S3.
- Nomes originais de arquivos.
- Dados pessoais.

Configurar a fila independentemente de:

- default
- video_validation

Não reduzir a concorrência das demais filas
para implementar o processamento de vídeos.

A fila deverá operar com prioridade uniforme,
selecionando inicialmente os jobs mais antigos,
sem garantir ordenação de conclusão.

Não implementar prioridades comerciais,
processamento preferencial ou filas por usuário.

## 11. Gerenciamento de capacidade

Utilizar os recursos existentes do Solid Queue,
Docker e Linux.

Configuração inicial:

| Parâmetro | Valor inicial |
| --- | --- |
| Processos dedicados à fila | 1 |
| Threads de jobs por processo | 1 |
| Threads FFmpeg por processamento | 2 |
| Timeout total do FFmpeg | 300 segundos |
| Limite inicial de espaço de endereçamento FFmpeg | 2 GiB |
| Limite de saída stdout e stderr | 256 KiB |
| Limite de arquivos de saída | 40.000.000 bytes |
| Espaço temporário por processamento | 256 MiB |
| Jobs ativos por depósito | 1 |
| Jobs pendentes e ativos globais | 100 |
| Jobs pendentes e ativos por usuário | 3 |
| Tentativas automáticas totais | 2 |
| Intervalo da retentativa | 60 segundos |
| Intervalo mínimo de nova solicitação | 60 segundos |
| Reserva mínima antes de iniciar novo job | 600 segundos até expiração |

Os valores são provisórios para DEV e TEST.

Todos os limites operacionais deverão ser
configuráveis por ambiente.

Utilizar configurações com nomes consistentes
com os padrões existentes, documentando
valores, unidades e comportamento.

Rejeitar configurações inválidas na inicialização.

### 11.1 Concorrência

Limitar a quantidade de jobs executados
simultaneamente pela configuração dos workers.

Não implementar loop próprio de gerenciamento
de threads.

Não implementar monitoramento dinâmico de CPU
para redimensionamento automático.

O limite de threads do FFmpeg não deverá ser
apresentado como limite rígido de utilização de CPU.

Configurar os limites de threads aplicáveis
à decodificação, codificação e filtros.

Quando houver processo de mídia dedicado,
permitir limites Docker independentes.

Se o mesmo container executar todas as filas,
não aplicar limites globais que prejudiquem
os demais trabalhos.

### 11.2 Capacidade da fila

Impedir que a quantidade de processamentos
pendentes e ativos ultrapasse o limite configurado.

A verificação de capacidade e o enfileiramento
deverão ser coordenados atomicamente utilizando
PostgreSQL.

Utilizar a solução transacional mais simples
compatível com a estrutura existente.

Não implementar contadores distribuídos
ou sistemas paralelos de filas.

Quando o limite global for atingido:

- Não criar novo job.
- Retornar HTTP 503.
- Código: processing_queue_full.
- Retry-After: 60.

Quando o limite por usuário for atingido:

- Não criar novo job.
- Retornar HTTP 429.
- Código: processing_user_limit.
- Retry-After: 60.

### 11.3 Expansão horizontal

Permitir execução da fila de processamento
em outra máquina futuramente.

Os workers deverão utilizar:

- PostgreSQL compartilhado.
- Solid Queue compartilhado.
- Storage primário compartilhado.
- A mesma versão compatível da aplicação.

Não compartilhar diretórios temporários
entre workers.

Nenhum job deverá depender de arquivo local
criado por outro processo ou servidor.

## 12. FFmpeg e dependências

Disponibilizar FFmpeg compatível com o FFprobe
introduzido no RF016.

Reutilizar a versão 7.1.4 como referência inicial,
desde que a distribuição seja tecnicamente adequada
e não apresente vulnerabilidade impeditiva conhecida.

Não substituir automaticamente o FFprobe existente.

Avaliar a distribuição atual e os mecanismos
de isolamento introduzidos no RF016.

Reutilizar o sandbox quando ele puder atender
à operação FFmpeg com segurança.

Não criar outro lançador personalizado
sem necessidade demonstrada.

O FFmpeg deverá disponibilizar os codificadores
e decodificadores necessários ao perfil:

- Decodificação H.264.
- Decodificação HEVC quando suportada.
- Decodificação VP8 e VP9.
- Decodificação AAC.
- Decodificação Opus.
- Codificação H.264 por libx264.
- Codificação AAC.
- Remux MOV/MP4.
- Leitura Matroska/WebM.

Verificar a disponibilidade efetiva dos componentes
na imagem resultante.

Não considerar a existência nominal do executável
como comprovação de suporte aos codecs.

Registrar:

- Versão instalada.
- Origem da distribuição.
- Componentes habilitados.
- Dependências introduzidas.
- Licenças relevantes.
- Impacto no tamanho da imagem.

A introdução do libx264 e de componentes GPL
deverá ser documentada para revisão jurídica
e de distribuição antes da produção.

Não realizar download de dependências em runtime.

## 13. Execução segura do FFmpeg

Executar FFmpeg como processo não privilegiado.

Utilizar argumentos separados.

Não utilizar shell para execução dos comandos.

Não aceitar comandos, argumentos, filtros,
caminhos ou URLs fornecidos pelo cliente.

Utilizar exclusivamente configurações definidas
pelo servidor.

Aplicar:

- Ambiente sem credenciais.
- Restrições de protocolos.
- Isolamento de filesystem.
- Timeout efetivo.
- Limites de recursos.
- Limites de saída.
- Diretório temporário privado.
- Permissões restritivas.

Preservar as garantias do sandbox do RF016.

O FFmpeg necessita criar um arquivo de saída.

Qualquer adaptação do sandbox deverá permitir
somente o acesso estritamente necessário
à entrada e à saída daquela execução.

Não conceder acesso genérico ao filesystem,
arquivos da aplicação ou credenciais.

Não conceder privilégios adicionais ao container.

Não permitir acesso de rede pelo subprocesso.

Encerrar o processo e seus descendentes
quando o timeout for atingido.

Não registrar stdout ou stderr brutos.

Não habilitar relatórios automáticos do FFmpeg.

## 14. Estratégia de processamento

### 14.1 Regras gerais

Preservar:

- Duração.
- Proporção da imagem.
- Orientação visual.
- Qualidade audiovisual.
- Sincronização entre áudio e vídeo.

Não:

- Cortar conteúdo automaticamente.
- Acelerar ou desacelerar o vídeo.
- Acrescentar marcas-d'água.
- Inserir trilhas de áudio.
- Alterar artisticamente as cores.
- Aplicar filtros de melhoria visual.
- Aumentar resolução.
- Aumentar FPS.
- Criar quadros artificialmente.

Vídeos sem áudio deverão permanecer sem áudio.

### 14.2 Seleção das trilhas

Utilizar a trilha principal identificada pelo RF016.

Preservar uma trilha real de vídeo.

Preservar uma trilha principal de áudio,
quando existente.

Não incluir:

- Capas incorporadas.
- Legendas.
- Trilhas de dados.
- Anexos.
- Trilhas auxiliares não selecionadas.

Não utilizar seleção automática de trilhas
quando ela divergir da seleção determinística
realizada na validação.

### 14.3 Remux

Utilizar stream copy para as trilhas compatíveis.

Produzir contêiner MP4.

Utilizar organização faststart para reprodução
futura progressiva.

Não aplicar filtros de resolução ou FPS
durante stream copy.

Não executar transcodificação automática
em caso de falha de remux.

Se o remux não produzir um resultado compatível,
registrar falha normalizada e reclassificar
o original quando houver necessidade comprovada
de transcodificação.

Exigir nova solicitação do titular antes
de iniciar uma transcodificação adicional.

### 14.4 Transcodificação de vídeo

Utilizar H.264 por libx264.

Configuração inicial:

- Preset: fast.
- CRF: 23.
- Pixel format: yuv420p.
- Bitrate máximo de referência: 4.500.000 bps.
- Buffer VBV de referência: 9.000.000 bits.
- Threads: conforme configuração operacional.
- Contêiner: MP4.
- Faststart: habilitado.

Utilizar controle de qualidade variável
com limitação de bitrate.

Não impor bitrate médio fixo de 4,5 Mbps
a todos os vídeos.

O bitrate de referência representa um limite
de estratégia de codificação, não uma meta
obrigatória de tamanho para cada vídeo.

Não recomprimir uma trilha compatível
quando somente o áudio precisar de alteração.

### 14.5 Resolução

Considerar orientação visual e proporção da imagem.

Para vídeos horizontais:

- Limite: 1920 x 1080.

Para vídeos verticais:

- Limite: 1080 x 1920.

Preservar a proporção original.

Redimensionar somente quando necessário.

Utilizar dimensões pares quando exigidas
pelo formato de pixels e pelo codificador.

Não esticar a imagem.

Não adicionar barras pretas automaticamente.

Não realizar crop.

Exemplos:

| Entrada | Resultado esperado |
| --- | --- |
| 3840 x 2160 | 1920 x 1080 |
| 2160 x 3840 | 1080 x 1920 |
| 1280 x 720 | Preservar resolução |
| 720 x 1280 | Preservar resolução |
| 640 x 480 | Preservar resolução |
| 1080 x 1080 | Preservar resolução |

### 14.6 FPS

Preservar taxas de frames menores ou iguais
a 30 FPS.

Não converter automaticamente:

- 24 FPS para 30 FPS.
- 25 FPS para 30 FPS.
- 29,97 FPS para 30 FPS.

Quando o FPS exceder 30, reduzir para no máximo
30 FPS, preservando a duração e a sincronização.

Não utilizar interpolação de frames.

Tratar vídeos com taxa variável sem introduzir
aceleração ou alteração indevida de duração.

### 14.7 Orientação e cores

Preservar a orientação visual correta.

Quando necessário, normalizar a orientação
durante transcodificação.

Evitar aplicação duplicada de rotação.

Não remover informação de orientação
sem preservar seu efeito visual.

Não implementar conversão HDR para SDR
sem uma estratégia técnica definida e testada.

Arquivos HDR que não possam ser preservados
com segurança pelo perfil provisório deverão
ser classificados como unsupported.

Não classificar como compatível um arquivo
cuja transformação possa provocar alteração
significativa de cor não controlada.

### 14.8 Áudio

Utilizar AAC-LC quando recodificação for necessária.

Bitrate de referência: 128 kbps.

Preservar áudio mono.

Preservar áudio estéreo.

Converter áudio com mais de dois canais para
estéreo quando o formato for suportado.

Não aumentar artificialmente a quantidade
de canais.

Não aplicar:

- Normalização automática de volume.
- Redução de ruído.
- Filtros de voz.
- Alterações de velocidade.

## 15. Metadados pessoais

Nos arquivos produzidos pelo servidor,
remover metadados pessoais desnecessários,
incluindo tags globais, tags de trilhas,
capítulos e anexos não essenciais.

Preservar informações técnicas indispensáveis
à reprodução, orientação e interpretação de cores.

Não incluir identificação do servidor,
usuário ou depósito nos metadados do vídeo.

A política definitiva de retenção de metadados
continua sujeita à aprovação.

Vídeos compatible deverão permanecer intactos
neste RF, inclusive quanto aos bytes existentes.

Não afirmar que todos os metadados pessoais
de vídeos compatible foram removidos.

Registrar essa limitação para resolução
antes da habilitação comercial.

## 16. Fluxo completo de processamento

Executar a seguinte sequência:

1. Receber solicitação autenticada do titular.
2. Confirmar depósito existente e pertencente ao titular.
3. Confirmar depósito em draft.
4. Confirmar vídeo original vigente.
5. Confirmar estado validated.
6. Confirmar perfil técnico identificado.
7. Confirmar classificação elegível.
8. Confirmar elegibilidade atual da cápsula.
9. Confirmar que restam pelo menos 600 segundos
   antes da expiração.
10. Confirmar ausência de processamento ativo.
11. Confirmar limites da fila e do usuário.
12. Criar ou atualizar a referência de processamento.
13. Registrar estado queued.
14. Enfileirar o job no Solid Queue.
15. Retornar HTTP 202.

O worker deverá:

16. Recuperar o processamento pelo UUID.
17. Confirmar identidade do job.
18. Confirmar que a versão do vídeo continua vigente.
19. Confirmar que o depósito continua em draft.
20. Confirmar elegibilidade e prazo restante.
21. Adquirir atomicamente a tentativa.
22. Alterar estado para processing.
23. Recuperar o original do storage primário.
24. Confirmar o tamanho recuperado.
25. Criar arquivos temporários privados.
26. Executar remux ou transcodificação.
27. Confirmar encerramento bem-sucedido do FFmpeg.
28. Confirmar existência e tamanho do arquivo final.
29. Executar FFprobe sobre o resultado.
30. Confirmar atendimento ao perfil técnico.
31. Confirmar preservação da duração.
32. Armazenar o resultado no storage primário.
33. Confirmar sucesso do armazenamento.
34. Revalidar identidade, ciclo, estado e expiração.
35. Persistir metadados do resultado.
36. Alterar estado para processed.
37. Remover arquivos temporários locais.

Não manter transações PostgreSQL abertas
durante transferência S3, execução FFmpeg
ou inspeção FFprobe.

## 17. Validação do resultado

Todo resultado produzido pelo FFmpeg deverá ser
validado independentemente antes de ser aceito.

Reutilizar o serviço de inspeção do RF016.

Confirmar:

- Contêiner MP4.
- Codec H.264.
- Formato de pixels yuv420p.
- Áudio AAC-LC, quando presente.
- Resolução compatível.
- FPS compatível.
- Tamanho positivo de até 40.000.000 bytes.
- Duração positiva e de até 60 segundos.
- Existência de trilha real de vídeo.
- Compatibilidade com o perfil vigente.

### 17.1 Preservação da duração

A diferença absoluta entre duração original
e duração processada não deverá exceder 100 ms.

Essa tolerância é provisória e contempla
diferenças de representação temporal entre
contêineres e trilhas.

Não utilizar essa tolerância para aceitar
resultado superior a 60 segundos.

Não truncar automaticamente vídeos para atingir
a duração máxima.

### 17.2 Tamanho excedido

Se o resultado ultrapassar o limite:

- Encerrar a operação.
- Não publicar o resultado.
- Não substituir o original.
- Excluir a saída temporária local.
- Registrar output_size_exceeded.
- Alterar estado para processing_failed.

Não executar automaticamente sucessivas
compressões com diferentes configurações.

Não realizar compressão em duas passagens
neste RF.

Não criar mecanismos adaptativos complexos
de ajuste de bitrate.

A estratégia definitiva de ajuste de tamanho
depende dos resultados do Video Lab.

## 18. Armazenamento do resultado

Reutilizar o bucket privado de vídeos temporários
introduzido pelo RF015.

Utilizar chave única gerada pelo servidor.

Formato conceitual:

temporary/processed-videos/<deposit_uuid>/<processing_uuid>/<attempt_uuid>

Nunca sobrescrever a chave do vídeo original.

Cada tentativa que produzir um objeto deverá
utilizar uma chave exclusiva.

Persistir a referência somente após confirmação
bem-sucedida do armazenamento.

Reutilizar os mecanismos de consistência S3
estabelecidos no RF015.

Em caso de resultado indeterminado:

- Não declarar sucesso.
- Não publicar referência não confirmada.
- Preservar o original.
- Registrar ocorrência de recuperação.
- Não excluir objetos cuja titularidade
  operacional não possa ser comprovada.

Não armazenar conteúdo binário no PostgreSQL.

Não replicar o resultado para o storage secundário.

Não implementar criptografia de preservação
neste RF.

## 19. Retenção e descarte do original

Preservar a regra de retenção de 24 horas.

O resultado processado deverá utilizar o mesmo
expires_at do vídeo original.

O processamento não deverá renovar o prazo.

O início de uma nova tentativa também não
deverá renovar expires_at.

Preservar o original durante:

- Processamento.
- Validação do resultado.
- Armazenamento do resultado.
- Falha operacional.
- Falha de compatibilidade.

Proposta de integração com RF018:

O original continuará temporariamente disponível
até a aprovação do resultado pelo titular.

Após aprovação, o original desnecessário deverá
ser descartado com segurança.

Como a RN-009 prevê descarte após processamento
bem-sucedido, registrar essa extensão temporária
como decisão técnica proposta, sujeita à
consolidação da regra no RF018.

Não implementar retenção permanente de duas versões.

Não permitir acesso ao original ou resultado
após expires_at.

A limpeza automática periódica permanece
no backlog RT-037.

## 20. Substituição concorrente do vídeo

Preservar a possibilidade de substituir o vídeo
original conforme RF015.

Se ocorrer substituição enquanto houver
processamento queued:

- Invalidar a execução antiga.
- Impedir início de novo trabalho sobre a versão antiga.
- Não afetar o novo vídeo.

Se ocorrer substituição enquanto houver
processamento em execução:

- Permitir que o worker finalize ou interrompa
  sua operação dentro dos limites existentes.
- Impedir publicação do resultado obsoleto.
- Remover somente objetos e arquivos pertencentes
  à execução antiga.
- Não modificar o estado do novo vídeo.

Se existir resultado processed associado
ao original substituído:

- Invalidar a referência anterior.
- Remover os objetos antigos com segurança
  após confirmação da substituição.
- Registrar falhas de limpeza para recuperação.

Não utilizar caminhos compartilhados
entre versões ou tentativas.

Não excluir objetos associados ao processamento
vencedor de uma operação concorrente.

## 21. Retentativas e cancelamentos

### 21.1 Retentativas automáticas

Permitir no máximo duas tentativas totais
por ciclo de processamento.

A tentativa adicional deverá ocorrer
após 60 segundos.

Realizar retry automático somente para
falhas transitórias confirmadas de infraestrutura.

Exemplos:

- Indisponibilidade transitória do S3.
- Falha transitória de conexão.
- Indisponibilidade temporária de persistência,
  quando a recuperação for segura.

Não repetir automaticamente:

- Codec não suportado.
- Arquivo inválido.
- Timeout FFmpeg.
- Limite de recursos excedido.
- Resultado incompatível.
- Tamanho excedido.
- Objeto original ausente.
- Divergência de tamanho.
- Expiração.
- Substituição do original.

### 21.2 Recuperação de execução interrompida

Reutilizar a estratégia de recuperação
introduzida no RF016.

Uma execução abandonada somente poderá ser
recuperada quando:

- A execução anterior não estiver ativa na fila.
- O intervalo operacional máximo tiver expirado.
- A versão original continuar vigente.
- O vídeo não estiver expirado.
- Não existir resultado válido confirmado.

Não iniciar nova execução enquanto a anterior
ainda possuir capacidade de publicar resultado.

### 21.3 Cancelamento

Permitir cancelamento explícito de processamento
queued ou processing.

O cancelamento deverá invalidar a capacidade
de publicação do resultado.

Para queued, o job não deverá executar FFmpeg.

Para processing, o worker deverá descartar
o resultado se o cancelamento ocorrer durante
a execução.

Não exigir mecanismo distribuído de interrupção
imediata do subprocesso.

O processo poderá finalizar dentro do timeout
configurado, sem publicar o resultado cancelado.

Preservar o original.

## 22. Endpoints

### 22.1 Consulta do vídeo existente

GET /api/v1/deposits/:deposit_id/video

Preservar o contrato do RF016.

Adicionar:

- video_profile.
- compatibility_status.
- compatibility_error_code.
- ready_for_preview.
- processing.

O campo processing deverá ser null quando
não existir processamento associado.

ready_for_preview deverá ser true somente quando:

- O original estiver validated e compatible; ou
- O processamento estiver processed e possuir
  resultado válido confirmado.

O vídeo também deverá estar vigente e não expirado.

ready_for_preview não representa aprovação
pelo titular ou autorização de pagamento.

Exemplo:

{
  "id": "<video_uuid>",
  "deposit_id": "<deposit_uuid>",
  "status": "validated",
  "video_profile": "video-profile-v1-dev",
  "compatibility_status": "transcoding_required",
  "compatibility_error_code": null,
  "ready_for_preview": true,
  "processing": {
    "id": "<processing_uuid>",
    "status": "processed",
    "operation": "transcode",
    "byte_size": 28700000,
    "content_type": "video/mp4",
    "duration_ms": 58000,
    "width": 1920,
    "height": 1080,
    "video_codec": "h264",
    "audio_codec": "aac",
    "frame_rate": 29.97,
    "error_code": null
  }
}

Preservar os demais campos existentes
do contrato RF016.

Não retornar storage_key, caminhos ou credenciais.

### 22.2 Solicitação de processamento

POST /api/v1/deposits/:deposit_id/video/processing

Não aceitar parâmetros técnicos fornecidos
pelo cliente.

A operação deverá ser determinada pelo servidor
com base na classificação vigente.

Aceitar corpo JSON vazio, quando exigido
pelo padrão HTTP existente.

Não aceitar:

- Codec.
- Bitrate.
- Resolução.
- FPS.
- CRF.
- Preset.
- Caminhos.
- Argumentos FFmpeg.
- URLs.

Respostas:

| Situação | HTTP |
| --- | --- |
| Processamento enfileirado | 202 |
| Sessão ausente ou inválida | 401 |
| Origem ou CSRF inválidos | 403 |
| Depósito inexistente ou de terceiro | 404 |
| Vídeo ausente ou expirado | 404 |
| Vídeo não validado | 409 |
| Vídeo já compatível | 409 |
| Processamento ativo ou concluído | 409 |
| Depósito ou cápsula inelegível | 409 |
| Tempo de retenção insuficiente | 409 |
| Formato não suportado | 422 |
| Limite individual atingido | 429 |
| Intervalo mínimo não respeitado | 429 |
| Fila global indisponível ou cheia | 503 |
| Falha de enfileiramento | 503 |

A solicitação deverá ser idempotente quanto
à criação de trabalho concorrente.

Duas solicitações simultâneas para o mesmo
vídeo não deverão criar dois processamentos ativos.

### 22.3 Consulta do processamento

GET /api/v1/deposits/:deposit_id/video/processing

Retornar os metadados do processamento
associado à versão vigente.

Retornar HTTP 200 quando existente.

Retornar HTTP 404 para:

- Depósito inexistente.
- Depósito de terceiros.
- Vídeo ausente.
- Vídeo expirado.
- Processamento inexistente.

Não retornar percentual fictício de conclusão.

Os estados queued, processing, processed,
processing_failed e cancelled são suficientes.

Não implementar WebSocket, SSE ou polling
controlado pelo servidor.

### 22.4 Cancelamento do processamento

POST /api/v1/deposits/:deposit_id/video/processing/cancel

Retornar:

- 200 para cancelamento confirmado.
- 401 para sessão inválida.
- 403 para origem ou CSRF inválidos.
- 404 para recurso inexistente ou de terceiro.
- 409 quando o estado não permitir cancelamento.

Não permitir cancelamento que remova
um resultado processed já disponibilizado.

Preservar o vídeo original.

### 22.5 Segurança HTTP

Todos os endpoints deverão preservar:

- Sessão normal elegível.
- Titularidade.
- Origem autorizada.
- CSRF nas operações de escrita.
- Cache-Control: no-store.
- Contratos normalizados de erro.

Não disponibilizar endpoints administrativos
para processamento ou consulta do conteúdo.

## 23. Códigos de erro

Utilizar códigos normalizados.

### 23.1 Classificação e solicitação

- video_already_compatible
- video_not_validated
- unsupported_video_profile
- unsupported_input_codec
- unsupported_video_characteristics
- processing_already_active
- processing_already_completed
- processing_queue_full
- processing_user_limit
- processing_retry_too_soon
- processing_expiration_too_close
- processing_enqueue_failed

### 23.2 Execução

- source_object_missing
- source_storage_unavailable
- source_size_mismatch
- temporary_storage_unavailable
- temporary_storage_limit
- ffmpeg_unavailable
- ffmpeg_timeout
- ffmpeg_resource_limit
- ffmpeg_execution_failed
- processing_interrupted
- output_missing
- output_size_exceeded
- output_validation_failed
- output_duration_mismatch
- output_profile_mismatch
- output_storage_unavailable
- processing_internal_error

Não expor mensagens brutas do FFmpeg,
PostgreSQL, SDK S3 ou filesystem.

## 24. Privilégios PostgreSQL e S3

Preservar a segregação dos papéis existentes.

### 24.1 Processo público

Permitir somente:

- Consultar metadados autorizados.
- Solicitar processamento.
- Consultar estado.
- Solicitar cancelamento.
- Coordenar substituição do original.

Não permitir que o processo público preencha
diretamente metadados de resultado reservado
ao worker.

Não conceder UPDATE irrestrito.

### 24.2 Worker

Permitir somente:

- Consultar contexto necessário.
- Adquirir execução.
- Atualizar estado operacional.
- Persistir resultado.
- Registrar erros normalizados.

Não conceder privilégios administrativos.

Preservar as garantias de colunas permanentes.

Testar INSERT e UPDATE reais sob os papéis
operacionais, considerando o comportamento
partial_inserts introduzido no RF016.

Não ampliar grants para contornar
comportamentos do Active Record.

### 24.3 Storage

Preservar a credencial de leitura utilizada
pela fila video_validation.

Criar identidade operacional específica
para escrita dos resultados processados,
se necessária para preservar menor privilégio.

A identidade de processamento deverá:

- Ler originais temporários.
- Gravar resultados temporários.
- Confirmar resultados gravados.
- Excluir somente objetos permitidos
  pelo fluxo de compensação de resultados.

Não permitir sobrescrita ou exclusão
de futuras memórias seladas.

Não ampliar a credencial de validação
para permitir escrita apenas por conveniência.

Validar as permissões efetivamente suportadas
pelo SeaweedFS existente.

Caso a separação por prefixo não seja suficiente,
apresentar a alternativa mínima de isolamento
antes de alterar a arquitetura de storage.

O processo administrativo deverá permanecer
sem acesso ao conteúdo dos vídeos.

## 25. Arquivos temporários

Utilizar diretório exclusivo por tentativa.

Não utilizar nomes de arquivos recebidos
dos clientes.

Aplicar permissões restritivas.

Verificar capacidade de disco temporário
antes de iniciar o processamento.

Impedir que a execução ultrapasse os limites
configurados de arquivos temporários.

Remover arquivos locais após:

- Sucesso.
- Falha.
- Timeout.
- Cancelamento.
- Expiração.
- Substituição.
- Descarte de resultado obsoleto.

Utilizar mecanismos de finalização garantida
na aplicação.

Registrar a possibilidade de arquivos residuais
em caso de interrupção abrupta do host.

Não implementar novo serviço de limpeza local.

## 26. Logs e privacidade

Registrar somente:

- UUID do processamento.
- UUID do vídeo.
- Operação.
- Estado.
- Código de erro normalizado.
- Duração operacional.
- Identificador de correlação existente.

Não registrar:

- Conteúdo de vídeo.
- Nome original.
- Metadados pessoais.
- Credenciais.
- Chaves S3.
- Caminhos privados.
- Comandos contendo informações privadas.
- Saída bruta FFmpeg ou FFprobe.

Não armazenar frames extraídos.

Não implementar reconhecimento facial,
transcrição ou análise semântica.

## 27. Escopo excluído

Não implementar:

- Aplicação Web.
- Aplicação Android.
- Aplicação iOS.
- WebCodecs.
- FFmpeg.wasm.
- Processamento no navegador.
- Preview ou reprodução de vídeos.
- Aprovação pelo titular.
- Pagamentos.
- Criptografia.
- Gestão de chaves.
- Gestão de nonces.
- Preservação redundante.
- Selamento.
- Limpeza automática de objetos expirados.
- Upload direto ao S3.
- Upload de originais de 500 MB.
- Compressão em GPU.
- Gerenciamento dinâmico de capacidade.
- Novos serviços externos.
- Monitoramento administrativo.
- Perfis técnicos gerenciáveis por interface.
- Compressão em múltiplas passagens.
- Refatorações não relacionadas.

Manter commercial_available igual a false.

Não iniciar o RF018.

## 28. Testes obrigatórios

### 28.1 Classificação

Comprovar:

- MP4/H.264/AAC compatível.
- Vídeo compatível sem áudio.
- MOV compatível por remux.
- WebM que necessita transcodificação.
- Vídeo HEVC suportado.
- Codec não suportado.
- Resolução acima do perfil.
- FPS acima do perfil.
- Formato de pixels incompatível.
- Tamanho acima do limite final.
- Vídeo rejeitado pelo RF016.
- Características HDR não suportadas.

### 28.2 Preservação sem recompressão

Comprovar para vídeo compatible:

- Ausência de job de processamento.
- Ausência de execução FFmpeg.
- Ausência de novo objeto S3.
- Preservação byte a byte do original.

### 28.3 Remux

Comprovar:

- Conversão MOV para MP4.
- Preservação das trilhas selecionadas.
- Ausência de recodificação.
- Resultado validado pelo FFprobe.
- Preservação da duração.
- Tratamento de falha sem perda do original.

### 28.4 Transcodificação

Comprovar:

- Conversão WebM para MP4.
- Codec H.264 resultante.
- Áudio AAC-LC quando existente.
- Preservação de vídeo sem áudio.
- Redução de resolução horizontal.
- Redução de resolução vertical.
- Preservação de resolução inferior.
- Ausência de upscale.
- Redução de FPS acima de 30.
- Preservação de FPS inferior.
- Preservação de orientação.
- Preservação da proporção.
- Conversão somente do áudio quando possível.
- Validação independente do resultado.

### 28.5 Recursos e segurança

Comprovar:

- Timeout efetivo.
- Limite de saída capturada.
- Limite de memória aplicado.
- Limite de tamanho do resultado.
- Rejeição por capacidade temporária insuficiente.
- Restrição de acesso à rede.
- Ambiente sem credenciais.
- Isolamento de caminhos.
- Remoção de arquivos locais.
- Ausência de dados privados nos logs.

### 28.6 Fila e concorrência

Comprovar:

- Processamento somente após solicitação explícita.
- Uma execução ativa por versão de vídeo.
- Duas solicitações concorrentes.
- Limite global da fila.
- Limite por usuário.
- Retentativa transitória.
- Ausência de retry para falha definitiva.
- Cancelamento antes da execução.
- Cancelamento durante execução.
- Substituição durante processamento.
- Expiração durante processamento.
- Descarte de resultado obsoleto.
- Recuperação de execução interrompida.

### 28.7 Persistência e storage

Comprovar:

- Metadados consistentes.
- Constraints e foreign keys.
- Imutabilidade dos identificadores.
- Original preservado após falha.
- Original preservado após sucesso neste RF.
- Resultado armazenado com chave independente.
- Ausência de referência para objeto não confirmado.
- Compensação segura de objetos candidatos.
- Preservação de expires_at.
- Privilégios reais PostgreSQL.
- Privilégios reais SeaweedFS.

### 28.8 API

Comprovar:

- Autenticação.
- Titularidade.
- Origem.
- CSRF.
- Códigos HTTP definidos.
- Rejeição de parâmetros técnicos fornecidos
  pelo cliente.
- Consulta de compatibilidade.
- Consulta de processamento.
- Solicitação manual.
- Cancelamento.
- Limites da fila.
- Ausência de acesso administrativo.
- Ausência de caminhos ou credenciais.
- Disponibilidade comercial desabilitada.

## 29. Jornada integrada obrigatória

Executar utilizando componentes reais:

- PostgreSQL.
- SeaweedFS.
- Solid Queue.
- Worker.
- FFmpeg.
- FFprobe.
- API HTTP.

Não utilizar mocks nessa jornada.

### Jornada A — Vídeo compatível

1. Login.
2. Criação do depósito.
3. Upload de MP4 compatível.
4. Validação RF016.
5. Classificação compatible.
6. ready_for_preview igual a true.
7. Ausência de job FFmpeg.
8. Original preservado byte a byte.

### Jornada B — Remux

1. Upload de MOV sintético compatível por remux.
2. Validação técnica.
3. Classificação remux_required.
4. Solicitação HTTP 202.
5. Execução pelo worker.
6. Resultado MP4 confirmado.
7. Consulta processed.
8. Original preservado.
9. Expiração preservada.

### Jornada C — Transcodificação

1. Upload de WebM sintético.
2. Validação técnica.
3. Classificação transcoding_required.
4. Solicitação HTTP 202.
5. Execução real FFmpeg.
6. Validação real FFprobe.
7. Resultado MP4/H.264 confirmado no S3.
8. Consulta processed.
9. Original preservado.
10. Expiração preservada.
11. Depósito permanecendo draft.

Comprovar também:

- Menor privilégio dos papéis envolvidos.
- Ausência de acesso administrativo aos objetos.
- Ausência de dados privados nos logs.
- commercial_available igual a false.

Utilizar arquivos sintéticos pequenos.

Não gerar vídeos grandes ou executar ensaios
de carga completos desnecessariamente.

Não marcar o RF como concluído caso a jornada
integrada obrigatória permaneça incompleta.

## 30. Estratégia de testes e eficiência

Seguir AGENTS.md.

Antes da primeira regressão:

- Atualizar a lista de rotas esperadas.
- Preparar banco com estado conhecido.
- Garantir limpeza adequada de fixtures.
- Conferir aliases e redes Docker.
- Conferir permissões de diretórios.
- Conferir schema e grants operacionais.

Executar testes direcionados durante
a implementação.

Executar a regressão padrão após estabilização.

Validar:

- Migration.
- Rollback seguro.
- Schema dump.
- Grants.
- OpenAPI.
- RuboCop.
- Brakeman.
- Configuração Docker.
- Integração real de mídia.
- Integração real da fila.
- Integração real do storage.

Realizar somente os builds necessários
à introdução do FFmpeg e seus componentes.

Reutilizar a imagem resultante nas validações.

Não repetir builds ou suítes aprovadas
sem alteração que afete suas garantias.

Não executar testes especializados de
criptografia ou preservação definitiva
sem impacto demonstrável.

Preservar todas as verificações obrigatórias
da CI.

## 31. Documentação

Atualizar somente os documentos afetados:

- Schema.
- Modelos e relacionamentos.
- Matriz de privilégios.
- OpenAPI.
- Configurações do worker.
- Configurações de processamento.
- Perfil técnico provisório.
- Operação DEV.
- Guia de recuperação.
- Backlog técnico.
- README.
- CHANGELOG.
- docs/rf/RF017.md.

Registrar a referência inicial de infraestrutura:

- 8 núcleos.
- 16 GB RAM.

Documentar que a capacidade de processamento
é configurável e não está vinculada
ao hardware de referência.

Registrar:

- Processamento prioritário no dispositivo.
- Aplicações Web, Android e iOS futuras.
- Processamento complementar no servidor.
- Perfil técnico comum.
- Preservação de arquivos compatíveis.
- Estratégia de remux.
- Estratégia de transcodificação.
- Limites operacionais provisórios.
- Limitações de compatibilidade.
- Dependências e licenças.

Preservar PD-10.

Preservar RT-037 e RT-038.

Não declarar os parâmetros provisórios
como homologados comercialmente.

## 32. Relatório final

Apresentar:

- Resumo da implementação.
- Perfil técnico adotado.
- Campos e entidades introduzidos.
- Classificações e estados.
- Fluxo de processamento.
- Endpoints implementados.
- Versão e componentes FFmpeg.
- Configuração das filas.
- Limites efetivamente aplicados.
- Privilégios PostgreSQL e S3.
- Evidência das três jornadas integradas.
- Testes executados.
- Resultados reais.
- Falhas e respectivas correções.
- Limitações.
- Decisões técnicas relevantes.
- Pendências.
- Critérios de aceitação.
- Versão resultante.

Informar, quando disponível:

- Quantidade de regressões completas.
- Quantidade de rodadas direcionadas.
- Quantidade de integrações reais.
- Quantidade de builds Docker.
- Quantidade de containers temporários.
- Motivos das reexecuções.

Informar também, para os arquivos sintéticos
utilizados nas jornadas:

- Tamanho original.
- Tamanho resultante.
- Operação realizada.
- Tempo de processamento.
- Resolução original e resultante.
- FPS original e resultante.
- Duração original e resultante.

Não interpretar essas medições como teste
de capacidade de produção.

Não criar mecanismos adicionais de instrumentação
exclusivamente para coletar métricas.

Não iniciar o RF018.