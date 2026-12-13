# RF016 — Validação técnica de vídeos

## 1. Objetivo

Implementar a validação técnica dos vídeos temporários
recebidos pelo RF015.

O backend deverá analisar independentemente os arquivos,
identificar suas características técnicas e determinar
se atendem aos requisitos de validação inicial.

Utilizar FFprobe para análise de metadados.

Não realizar compressão, conversão, transcodificação
ou decodificação integral dos vídeos neste RF.

Versão da aplicação: 0.16.0.
Versão OpenAPI: 1.9.0.

## 2. Referências

- PROJECT_SPECIFICATION.md
- ARCHITECTURE.md
- BUSINESS_RULES.md
- SECURITY.md
- PENDING_DECISIONS.md
- RF003 — Abstração de armazenamento.
- RF014 — Depósitos individuais.
- RF015 — Recebimento e armazenamento temporário.

Regras de negócio relacionadas:

- RN-006: duração máxima de 60 segundos.
- RN-007: validação técnica obrigatória.
- RN-008: aprovação pelo titular antes do pagamento.
- RN-009: retenção temporária.
- RN-023: privacidade do conteúdo.

Preservar PD-10 como pendente.

## 3. Arquitetura

Utilizar:

- FFprobe para análise técnica.
- Solid Queue para execução assíncrona.
- PostgreSQL para estados e metadados.
- SeaweedFS primário para recuperação do arquivo.
- Worker existente para execução da validação.

Não executar FFprobe durante a requisição de upload.

Não criar um novo serviço Docker exclusivamente
para validação de mídia.

Não introduzir Redis, Sidekiq, microsserviços
ou mecanismos distribuídos adicionais.

Reutilizar a infraestrutura existente.

A funcionalidade permanecerá restrita a DEV e TEST,
com arquivos sintéticos.

## 4. Dependência FFprobe

Disponibilizar FFprobe na imagem utilizada pelo worker.

Utilizar distribuição confiável, versão identificável
e compatível com o ambiente Linux existente.

Registrar a versão efetivamente instalada.

Não instalar dependências adicionais de processamento
de mídia além das necessárias.

O worker deverá identificar a indisponibilidade
do executável e tratar a ocorrência como falha técnica,
sem classificar o vídeo como inválido.

Não baixar executáveis durante a execução da aplicação.

## 5. Estados do vídeo

Ampliar os estados existentes de DepositVideo:

| Estado | Descrição |
| --- | --- |
| uploaded | Arquivo armazenado, aguardando validação |
| validating | Validação técnica em execução |
| validated | Aprovado na validação técnica inicial |
| rejected | Arquivo não atende às regras de validação |
| validation_failed | Validação interrompida por falha técnica |

Transições permitidas:

uploaded → validating
validating → validated
validating → rejected
validating → validation_failed
validation_failed → validating

O estado validated não representa aprovação definitiva
do formato comercial, aprovação pelo usuário
ou autorização para pagamento.

Preservar o estado draft do depósito.

Não alterar automaticamente o estado do depósito
em função do resultado da validação.

O estado do vídeo não poderá ser definido pelo cliente.

## 6. Persistência

Ampliar a tabela deposit_videos existente.

Adicionar os seguintes campos:

| Campo | Tipo | Nullable |
| --- | --- | --- |
| duration_ms | Bigint | Sim |
| width | Integer | Sim |
| height | Integer | Sim |
| video_codec | String | Sim |
| audio_codec | String | Sim |
| frame_rate | Decimal | Sim |
| container_format | String | Sim |
| validated_at | Timestamp | Sim |
| validation_started_at | Timestamp | Sim |
| validation_error_code | String | Sim |

Regras:

- duration_ms deverá representar duração em milissegundos.
- width e height representam dimensões codificadas.
- frame_rate representa FPS médio, quando determinável.
- audio_codec deverá ser null quando não existir áudio.
- validated_at registra a conclusão bem-sucedida.
- validation_started_at registra o início da tentativa.
- validation_error_code armazena somente códigos internos
  de erro previamente definidos.

Utilizar precisão decimal suficiente para representar
taxas como 23,976, 29,970 e 59,940 FPS.

Não armazenar a resposta JSON completa do FFprobe.

Não persistir metadados como localização, fabricante,
modelo de dispositivo, comentários ou tags pessoais.

Não criar tabela adicional de histórico de validações.

Atualizar os CHECKs existentes para os novos estados.

Garantir consistência entre estado e metadados.

Vídeos validated deverão possuir duração, dimensões,
codec de vídeo, contêiner e validated_at válidos.

## 7. Disparo da validação

Após a confirmação da referência do vídeo no RF015,
agendar um job de validação no Solid Queue.

Nome de referência:

ValidateDepositVideoJob

O job receberá somente o UUID do vídeo.

Não incluir nos argumentos:

- Conteúdo do arquivo.
- Credenciais.
- Chave de armazenamento.
- Nome original.
- Dados pessoais.

O job deverá ser disponibilizado somente após
a confirmação da referência persistida.

Reutilizar a estratégia existente de enfileiramento
transacional quando compatível com o fluxo.

Garantir que uma falha de enfileiramento não produza
um vídeo falsamente classificado como validated.

Se não for possível agendar a validação,
manter a referência do vídeo e registrar a falha
para permitir nova solicitação.

A requisição de upload continuará retornando
201 ou 200 após armazenamento bem-sucedido.

Não aguardar a conclusão do FFprobe.

## 8. Fluxo do worker

Executar a seguinte sequência:

1. Localizar o vídeo pelo UUID recebido.
2. Confirmar que a referência continua vigente.
3. Confirmar que o depósito permanece em draft.
4. Confirmar que o vídeo ainda não expirou.
5. Adquirir atomicamente a execução da validação.
6. Alterar o estado para validating.
7. Registrar validation_started_at em UTC.
8. Recuperar o arquivo do storage primário.
9. Gravar o arquivo em diretório temporário privado.
10. Conferir o tamanho recebido.
11. Executar FFprobe com limites de recursos.
12. Interpretar os metadados permitidos.
13. Aplicar as regras de validação.
14. Revalidar a identidade e vigência do vídeo.
15. Persistir o resultado.
16. Remover os arquivos temporários locais.

Não manter transação PostgreSQL aberta durante
a recuperação S3 ou execução do FFprobe.

Caso o vídeo tenha sido substituído, removido
ou tenha expirado durante o processamento,
descartar o resultado da validação.

Nunca aplicar o resultado ao vídeo substituto.

A validação não poderá renovar expires_at.

A suspensão da cápsula não deverá apagar ou alterar
automaticamente os resultados de vídeos existentes.

As regras para novas operações comerciais continuam
sendo avaliadas independentemente.

## 9. Execução segura do FFprobe

Utilizar chamada de subprocesso com argumentos
separados, sem interpolação em comandos shell.

Executar somente sobre arquivo local temporário
criado pela aplicação.

Não aceitar URLs, caminhos ou argumentos
FFprobe fornecidos pelo cliente.

Restringir o acesso aos protocolos necessários
para leitura do arquivo local.

Não permitir que o arquivo provoque consultas
HTTP, HTTPS ou outras conexões externas.

Restringir os formatos de entrada aos contêineres
aceitos pelo RF015.

Utilizar saída JSON limitada aos campos necessários.

Referência conceitual:

ffprobe
  -v error
  -protocol_whitelist file
  -show_entries <campos autorizados>
  -of json
  <arquivo temporário>

A chamada acima é uma referência de argumentos,
não autorização para execução sem isolamento.

Não utilizar:

- show_frames
- show_packets
- count_frames
- count_packets

Não executar análise integral de todos os frames.

Não iniciar processos FFmpeg de transcodificação.

Não registrar stdout ou stderr completos nos logs.

Limitar a quantidade de saída capturada do subprocesso.

Executar com ambiente reduzido, sem repassar
credenciais PostgreSQL, S3 ou outros segredos.

Preservar a execução não privilegiada.

Se a implementação exigir ampliação relevante
dos privilégios do container, apresentar a proposta
antes de implementá-la.

## 10. Limites operacionais iniciais

Adotar os seguintes limites provisórios em DEV e TEST:

| Parâmetro | Valor inicial |
| --- | --- |
| Tamanho máximo do arquivo | 64 MiB |
| Duração máxima | 60.000 ms |
| Timeout do FFprobe | 15 segundos |
| Limite de saída capturada | 256 KiB |
| Limite inicial de memória do subprocesso | 256 MiB |
| Validações simultâneas por processo worker | 1 |
| Tentativas automáticas totais | 2 |
| Intervalo da tentativa adicional | 60 segundos |

Aplicar os limites de tempo e memória efetivamente
ao subprocesso, utilizando os recursos Linux disponíveis.

Em caso de timeout, encerrar o processo e garantir
que ele não permaneça consumindo recursos.

O timeout do FFprobe não inclui a transferência S3.

As operações S3 deverão continuar utilizando
os limites de conexão e leitura existentes.

Utilizar configuração externa para limites operacionais.

Valores inválidos de configuração deverão ser rejeitados.

A concorrência deverá ser configurada no worker
existente ou em sua configuração de filas.

Não introduzir mecanismo de semáforo distribuído.

Não reduzir indiscriminadamente a capacidade
das demais filas existentes.

Os valores acima não representam dimensionamento
definitivo de produção.

## 11. Regras de validação

### 11.1 Contêiner

Aceitar inicialmente:

- MP4.
- QuickTime/MOV.
- WebM.

O contêiner identificado deverá ser compatível
com os formatos aceitos no RF015.

Não confiar exclusivamente na extensão,
Content-Type ou assinatura inicial do upload.

### 11.2 Duração

A duração deverá ser:

- Identificável.
- Finita.
- Maior que zero.
- Menor ou igual a 60 segundos.

Avaliar a duração com a precisão disponível,
antes de converter para milissegundos.

Não aceitar valores superiores a 60 segundos
por efeito de arredondamento.

Utilizar a duração do contêiner e das trilhas
de mídia relevantes quando disponíveis.

Não aceitar arquivo quando uma duração confiável
não puder ser determinada.

Exemplos:

| Duração | Resultado |
| --- | --- |
| 0 segundos | Rejeitado |
| 1 segundo | Aceito |
| 59,999 segundos | Aceito |
| 60 segundos | Aceito |
| 60,001 segundos | Rejeitado |
| 61 segundos | Rejeitado |
| Indeterminada | Rejeitado |

### 11.3 Trilha de vídeo

Exigir ao menos uma trilha real de vídeo.

Não considerar imagens de capa incorporadas,
attached pictures ou thumbnails como trilhas
válidas de vídeo.

As dimensões deverão ser positivas.

O codec de vídeo deverá ser identificável.

Arquivos contendo exclusivamente áudio
deverão ser rejeitados.

Quando existir mais de uma trilha de vídeo real,
selecionar deterministicamente a trilha principal,
preferindo a trilha marcada como default.

Não implementar edição ou remoção de trilhas.

### 11.4 Áudio

O áudio permanece opcional.

Vídeos sem áudio não deverão ser rejeitados
exclusivamente por essa condição.

Registrar o codec da trilha principal de áudio
quando disponível.

### 11.5 Resolução e FPS

Extrair resolução e taxa média de frames.

Não impor resolução comercial de 1080p
ou limite comercial de 30 FPS neste RF.

Não rejeitar vídeo exclusivamente por utilizar
resolução ou FPS diferentes dos parâmetros
experimentais do Video Lab.

Valores inválidos ou não representáveis
não deverão causar falhas de persistência.

Quando a taxa média de frames não puder
ser determinada, registrar null.

### 11.6 Codecs e tamanho comercial

Não restringir a validação inicial exclusivamente
a H.264 ou AAC.

Não implementar ainda os limites comerciais
definitivos de tamanho, bitrate ou resolução.

Esses parâmetros continuam subordinados à PD-10.

A aprovação técnica inicial não comprova
compatibilidade definitiva de reprodução
em todos os dispositivos.

## 12. Resultados e códigos de erro

### 12.1 Vídeo validado

Quando todas as regras forem atendidas:

- status = validated
- Persistir metadados permitidos.
- validated_at = horário UTC atual.
- validation_error_code = null.

### 12.2 Vídeo rejeitado

Utilizar status rejected quando houver
evidência de arquivo tecnicamente inválido.

Códigos previstos:

| Código | Motivo |
| --- | --- |
| invalid_container | Contêiner inválido ou incompatível |
| invalid_media | Arquivo não reconhecido como mídia válida |
| duration_unavailable | Duração não determinável |
| duration_exceeded | Duração superior a 60 segundos |
| invalid_duration | Duração inválida ou não positiva |
| video_stream_missing | Ausência de trilha real de vídeo |
| invalid_video_dimensions | Dimensões inválidas |
| video_codec_unavailable | Codec de vídeo não identificado |

Não realizar retry automático de rejeições definitivas.

O usuário poderá substituir o vídeo
utilizando o endpoint do RF015.

### 12.3 Falha técnica

Utilizar status validation_failed quando
não for possível concluir a análise por falha operacional.

Códigos previstos:

| Código | Motivo |
| --- | --- |
| storage_unavailable | Falha na recuperação S3 |
| storage_object_missing | Objeto referenciado não encontrado |
| storage_size_mismatch | Tamanho recuperado divergente |
| probe_unavailable | FFprobe indisponível |
| probe_timeout | Tempo máximo excedido |
| probe_resource_limit | Limite de recursos excedido |
| probe_output_invalid | Saída não interpretável ou excessiva |
| validation_interrupted | Execução interrompida |
| validation_enqueue_failed | Falha de enfileiramento |
| validation_internal_error | Falha interna inesperada |

Não classificar falha de infraestrutura
como vídeo inválido.

Não retornar mensagens internas do FFprobe.

Não apagar automaticamente o arquivo
em caso de rejeição ou falha técnica.

A expiração original permanece válida.

## 13. Retentativas e recuperação

Realizar no máximo duas tentativas automáticas
por ciclo de validação.

A tentativa adicional deverá ocorrer
após 60 segundos.

Aplicar retry automático somente a falhas
potencialmente transitórias de infraestrutura.

Não repetir automaticamente:

- Rejeições técnicas.
- Arquivos inexistentes.
- Divergências de tamanho.
- FFprobe indisponível.
- Limites de tempo ou recursos excedidos.

Utilizar os mecanismos nativos do Solid Queue
e Active Job.

Não criar um mecanismo próprio de filas.

Impedir a execução concorrente de duas validações
para o mesmo vídeo.

Um vídeo não poderá permanecer indefinidamente
impossibilitado de nova validação após interrupção
do processo worker.

Adotar uma recuperação simples para estados
validating abandonados, considerando:

- Timeout configurado de subprocesso.
- Limites existentes de transferência.
- Estado efetivo do job.
- Horário de início da validação.

Não criar uma nova rotina periódica global
de recuperação neste RF.

Não recuperar uma execução ainda ativa.

Documentar o procedimento de recuperação
para interrupções não resolvidas automaticamente.

## 14. Endpoints

### 14.1 Upload existente

PUT /api/v1/deposits/:deposit_id/video

Preservar o contrato do RF015.

Após gravação bem-sucedida, agendar a validação.

Retornar:

- 201 na primeira gravação.
- 200 na substituição.
- Estado inicial uploaded.

O resultado da validação será consultado
posteriormente pelo cliente.

### 14.2 Consulta existente

GET /api/v1/deposits/:deposit_id/video

Ampliar a resposta existente com:

- duration_ms
- width
- height
- video_codec
- audio_codec
- frame_rate
- container_format
- validated_at
- validation_error_code

Os campos ainda não disponíveis deverão ser null.

Preservar:

- Titularidade.
- Autenticação.
- Cache-Control: no-store.
- Omissão de vídeos expirados.
- Resposta 404 uniforme.
- Ausência de caminhos internos e credenciais.

Exemplo de vídeo validado:

{
  "id": "<uuid>",
  "deposit_id": "<uuid>",
  "byte_size": 31457280,
  "content_type": "video/mp4",
  "status": "validated",
  "duration_ms": 58000,
  "width": 1920,
  "height": 1080,
  "video_codec": "h264",
  "audio_codec": "aac",
  "frame_rate": 29.97,
  "container_format": "mp4",
  "uploaded_at": "2026-12-12T12:00:00Z",
  "expires_at": "2026-12-13T12:00:00Z",
  "validated_at": "2026-12-12T12:00:08Z",
  "validation_error_code": null
}

### 14.3 Nova solicitação de validação

POST /api/v1/deposits/:deposit_id/video/validation

Permitir que o titular solicite nova análise
do vídeo vigente quando uma validação anterior
falhar por motivo técnico.

Também permitir recuperar um vídeo uploaded
que não possua validação ativa ou agendada.

Exigir:

- Sessão normal elegível.
- Titularidade.
- Origem autorizada.
- CSRF.
- Depósito em draft.
- Vídeo não expirado.

Não aceitar parâmetros de configuração
do FFprobe fornecidos pelo cliente.

Resultados:

| Situação | HTTP |
| --- | --- |
| Validação agendada | 202 |
| Não autenticado | 401 |
| Origem ou CSRF inválidos | 403 |
| Depósito de terceiro ou inexistente | 404 |
| Vídeo ausente ou expirado | 404 |
| Validação já ativa ou agendada | 409 |
| Vídeo validated ou rejected | 409 |
| Depósito inelegível | 409 |
| Falha de enfileiramento | 503 |

Reutilizar os mecanismos existentes de autenticação,
erros e controle de frequência.

Não introduzir uma infraestrutura nova de rate limiting.

Aplicar intervalo mínimo de 60 segundos entre
solicitações manuais aceitas para o mesmo vídeo,
sem permitir contornar a execução única por vídeo.

Não renovar expires_at.

## 15. Permissões

Revisar os privilégios PostgreSQL
introduzidos no RF015.

O worker deverá possuir somente os acessos
necessários para recuperar o contexto da validação
e atualizar os estados e metadados correspondentes.

O processo público deverá preservar os acessos
necessários ao upload, substituição, consulta
e solicitação de validação.

Não conceder UPDATE irrestrito da tabela.

Preservar a imutabilidade das associações
e identificadores durante cada versão do vídeo.

O worker de validação deverá possuir acesso
somente de leitura ao bucket temporário pertinente.

Não conceder ao worker de validação permissão
para excluir ou sobrescrever vídeos.

Preservar o isolamento das futuras memórias seladas.

O processo administrativo continuará sem acesso
ao conteúdo dos vídeos.

Não ampliar privilégios da administração.

## 16. Concorrência e consistência

Garantir os seguintes comportamentos:

- Jobs duplicados não realizam duas validações
  simultâneas do mesmo vídeo.
- Substituições mantêm UUIDs distintos.
- Resultado de vídeo antigo não afeta o novo vídeo.
- Expiração durante a análise impede publicação
  de resultado válido para o vídeo expirado.
- Interrupção técnica não apaga o vídeo.
- Retry não altera o arquivo armazenado.
- Validação não prolonga o prazo de retenção.
- Estado validated não altera commercial_available.

Utilizar transações curtas e operações condicionais
sobre a identidade e o estado do vídeo.

Não manter locks durante operações S3
ou execução do subprocesso.

## 17. Arquivos temporários e logs

Criar arquivos locais em diretórios privados
com permissões restritivas.

Utilizar nomes gerados pela aplicação.

Não reutilizar o nome original enviado pelo cliente.

Remover arquivos temporários locais ao concluir:

- Validação bem-sucedida.
- Rejeição.
- Timeout.
- Falha técnica.
- Descarte por substituição ou expiração.

Utilizar mecanismos de finalização existentes
da linguagem e da aplicação.

Registrar somente:

- UUID do vídeo.
- Estado resultante.
- Código de erro normalizado.
- Tempo de execução.
- Identificador de correlação existente.

Não registrar conteúdo do vídeo, nomes originais,
tags pessoais, credenciais ou saída bruta do FFprobe.

Registrar a limitação de limpeza em caso de
interrupção abrupta do processo ou do host.

## 18. Backlog técnico

Registrar oficialmente a pendência:

Título: Limpeza automática de vídeos temporários.
Origem: RF015.
Prioridade: Alta.
Status: Pendente.
Prazo: Antes da habilitação comercial.

Escopo futuro:

- Limpeza física dos objetos ao atingir expires_at.
- Retenção temporária de 24 horas.
- Proteção de pagamentos confirmados, em trânsito
  e em conciliação.
- Proibição de exclusão automática de memórias seladas.
- Processamento em pequenos lotes.
- Tratamento seguro de falhas e retries.
- Recuperação de objetos órfãos.
- Reutilização do Solid Queue.

Atribuir o próximo identificador disponível
no backlog existente ou consolidar com registro
equivalente, evitando duplicidade.

Não implementar a limpeza automática neste RF.

Preservar PD-10 e as demais pendências existentes.

Registrar a necessidade de homologação futura
dos limites de recursos do FFprobe e do worker.

## 19. Fora do escopo

- Compressão e transcodificação.
- Processamento no navegador.
- Definição definitiva de parâmetros comerciais.
- Decodificação integral dos frames.
- Pré-visualização.
- Aprovação pelo usuário.
- Criptografia de memórias.
- Mensagens privadas.
- Pagamentos.
- Selamento.
- Replicação definitiva.
- Limpeza automática de vídeos expirados.
- Reconhecimento facial.
- Transcrição.
- Análise semântica ou por IA.
- Inspeção humana rotineira.
- Novos serviços de processamento.
- Refatorações não relacionadas.

Não iniciar o RF017.

## 20. Testes obrigatórios

### Validação técnica

Comprovar:

- MP4 válido.
- QuickTime válido.
- WebM válido.
- Vídeo sem áudio.
- Arquivo contendo apenas áudio.
- Arquivo com imagem de capa e sem vídeo real.
- Arquivo inválido ou truncado, quando detectável
  pela análise inicial.
- Duração inferior a 60 segundos.
- Duração exatamente igual a 60 segundos.
- Duração superior a 60 segundos.
- Duração indeterminada.
- Extração dos metadados permitidos.

Utilizar fixtures sintéticas pequenas.

Testar fronteiras de duração por metadados
controlados e complementar com vídeos reais sintéticos.

Não gerar arquivos grandes sem necessidade.

### Segurança e recursos

Comprovar:

- Timeout efetivo do subprocesso.
- Limite de memória aplicado.
- Limite de saída capturada.
- Bloqueio de protocolos externos.
- Ausência de credenciais no ambiente do subprocesso.
- Ausência de metadados pessoais nos logs.
- Remoção dos arquivos temporários após falha.
- Isolamento dos privilégios PostgreSQL e S3.

### Jobs e concorrência

Comprovar:

- Enfileiramento após armazenamento confirmado.
- Execução assíncrona pelo worker.
- Job duplicado sem processamento simultâneo.
- Substituição durante validação.
- Expiração durante validação.
- Falha de recuperação S3.
- Retry de falha transitória.
- Ausência de retry para rejeição definitiva.
- Recuperação de validação interrompida.

### API

Comprovar:

- Consulta dos estados.
- Consulta dos metadados.
- Rejeição de acesso a depósitos de terceiros.
- Solicitação autorizada de nova validação.
- Bloqueio de nova validação concorrente.
- Preservação da expiração original.
- Disponibilidade comercial desabilitada.

### Integração real

Executar uma jornada real utilizando:

- PostgreSQL.
- SeaweedFS primário.
- Solid Queue.
- Worker.
- FFprobe instalado.
- Arquivo de vídeo sintético.

Comprovar o fluxo completo desde upload
até consulta do estado validated.

Validar os privilégios operacionais envolvidos.

## 21. Estratégia de execução dos testes

Seguir o AGENTS.md atualizado.

Executar testes direcionados durante a implementação.

Executar a regressão padrão após estabilização.

Validar:

- Migration e constraints.
- Grants afetados.
- OpenAPI.
- RuboCop.
- Brakeman.
- Configuração Docker.
- Integração real de mídia, fila e storage.

Realizar o build necessário para incorporar FFprobe,
caso ele ainda não esteja disponível.

Reutilizar a imagem resultante nas validações
subsequentes.

Evitar ambientes concorrentes com aliases Docker
duplicados.

Não repetir testes especializados de criptografia
ou preservação definitiva sem impacto demonstrável.

Preservar todas as verificações obrigatórias da CI.

## 22. Documentação

Atualizar somente os documentos afetados:

- Schema e modelos.
- Matriz de privilégios PostgreSQL.
- OpenAPI.
- Operação do worker e configuração DEV.
- Configuração FFprobe.
- Backlog técnico.
- CHANGELOG.
- docs/rf/RF016.md.

Documentar claramente a distinção entre:

- Validação técnica inicial.
- Compatibilidade comercial definitiva.
- Aprovação pelo titular.
- Criptografia e preservação.
- Selamento.

Não ratificar a PD-10.

Não declarar integridade completa do conteúdo
com base somente na análise FFprobe.

## 23. Relatório final

Apresentar:

- Resumo da implementação.
- Estados e transições.
- Campos persistidos.
- Endpoints.
- Versão FFprobe.
- Limites efetivamente aplicados.
- Fluxo do worker.
- Privilégios introduzidos.
- Testes executados e resultados.
- Falhas e respectivas correções.
- Limitações e pendências.
- Critérios de aceitação.
- Versão final.

Para avaliação de eficiência, informar,
quando disponível:

- Execuções completas do RSpec.
- Execuções direcionadas.
- Execuções de integração real.
- Builds Docker.
- Containers temporários.
- Motivos de reexecuções relevantes.

Não criar instrumentação exclusivamente
para coletar essas métricas.

Não iniciar o próximo RF.