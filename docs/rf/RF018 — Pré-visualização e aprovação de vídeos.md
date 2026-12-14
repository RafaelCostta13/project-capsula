# RF018 — Pré-visualização e aprovação de vídeos

## 1. Objetivo

Implementar a reprodução privada e a aprovação explícita
do vídeo que será utilizado nas futuras etapas de
criptografia, preservação e selamento do depósito.

O titular deverá poder:

- Consultar a disponibilidade do vídeo para reprodução.
- Assistir ao vídeo compatível ou processado.
- Aprovar explicitamente a versão apresentada.
- Consultar o estado da aprovação.
- Revogar a aprovação antes do compromisso financeiro.
- Substituir o vídeo antes do compromisso financeiro.

A aprovação deverá estar vinculada à identidade
e à integridade do conteúdo efetivamente apresentado.

Versão da aplicação: 0.18.0.
Versão OpenAPI: 1.11.0.

## 2. Referências obrigatórias

- AGENTS.md.
- PROJECT_SPECIFICATION.md.
- ARCHITECTURE.md.
- BUSINESS_RULES.md.
- SECURITY.md.
- PENDING_DECISIONS.md.
- RF003 — Abstração de armazenamento.
- RF014 — Depósitos individuais.
- RF015 — Recebimento e armazenamento temporário.
- RF016 — Validação técnica de vídeos.
- RF017 — Processamento e compressão de vídeos.

Regras de negócio:

- RN-006 — Características dos vídeos.
- RN-007 — Validação técnica.
- RN-008 — Aprovação pelo titular antes do pagamento.
- RN-009 — Retenção temporária e descarte do original.
- RN-010 — Preservação e selamento.
- RN-012 — Titularidade exclusiva.
- RN-023 — Restrição de acesso administrativo.

Preservar:

- PD-10 — Parâmetros definitivos de vídeo.
- RT-037 — Limpeza automática de vídeos temporários.
- RT-038 — Homologação de recursos e formatos.

A implementação permanecerá restrita a DEV e TEST,
com conteúdo sintético.

## 3. Arquitetura

Reutilizar:

- Rails API.
- PostgreSQL.
- SeaweedFS primário.
- Autenticação e sessões existentes.
- Abstração de armazenamento RF003.
- Domínio de vídeos dos RF015 a RF017.
- Mecanismos de concorrência existentes.

Não introduzir:

- Novos serviços.
- Redis.
- Microsserviços.
- Servidores de streaming dedicados.
- CDN para vídeos privados.
- WebSocket ou SSE.
- HLS ou DASH.
- Transcodificação durante reprodução.

A reprodução deverá utilizar o arquivo existente,
sem executar FFmpeg ou FFprobe a cada solicitação.

Não criar cópias adicionais exclusivamente
para disponibilizar a pré-visualização.

## 4. Seleção do vídeo para pré-visualização

Determinar no backend qual arquivo representa
o vídeo final disponível para aprovação.

### 4.1 Vídeo original compatível

Quando:

- DepositVideo.status = validated.
- compatibility_status = compatible.
- O vídeo estiver vigente e não expirado.

Utilizar o objeto original.

Preservar exatamente os bytes armazenados.

Não criar novo objeto S3.

### 4.2 Vídeo processado

Quando:

- O processamento pertencer à versão vigente.
- DepositVideoProcessing.status = processed.
- O resultado possuir metadados válidos.
- O resultado tiver armazenamento confirmado.
- O vídeo ainda não estiver expirado.

Utilizar exclusivamente o resultado processado.

Não utilizar o original como fallback de reprodução
quando o resultado processado estiver indisponível.

### 4.3 Vídeo indisponível

Não disponibilizar reprodução quando:

- O vídeo ainda estiver sendo validado.
- O vídeo tiver sido rejeitado.
- A validação tiver falhado.
- O vídeo for unsupported.
- O processamento necessário não tiver sido concluído.
- O vídeo tiver expirado.
- A referência não estiver mais vigente.
- O depósito não pertencer ao titular.
- O depósito não estiver em estado autorizado.

Não disponibilizar vídeos tecnicamente incompatíveis
apenas porque o navegador consegue reproduzi-los.

## 5. Identidade do conteúdo final

Cada versão reproduzível deverá possuir
uma identidade inequívoca.

A identidade deverá incluir:

- UUID do DepositVideo.
- UUID do resultado processado, quando aplicável.
- Origem do conteúdo: original ou processed.
- Identificação do perfil técnico.
- Tamanho exato em bytes.
- SHA-256 do conteúdo final.

A identidade do resultado processado deverá
distinguir tentativas diferentes que reutilizem
a mesma entidade DepositVideoProcessing.

O UUID da entidade de processamento, isoladamente,
não é suficiente para identificar os bytes finais.

Utilizar a identidade imutável do objeto confirmado
ou identificador exclusivo do resultado da tentativa.

Não utilizar ETag como substituto do SHA-256.

Não aceitar SHA-256 informado pelo cliente
como evidência de integridade.

## 6. Cálculo e persistência do SHA-256

Calcular o SHA-256 sobre os bytes exatos
do conteúdo que será reproduzido e aprovado.

Utilizar leitura incremental.

Não carregar integralmente o arquivo em memória.

### 6.1 Original compatível

Reutilizar a leitura realizada durante a validação
do RF016 para calcular o SHA-256 do arquivo.

Persistir o resultado juntamente com a classificação
da versão correspondente.

Não realizar download adicional do S3 apenas para
calcular um hash que poderia ser obtido durante
a leitura já necessária à validação.

### 6.2 Resultado processado

Calcular o SHA-256 sobre o arquivo de saída final,
após sua produção e antes da confirmação definitiva
da referência do resultado.

Garantir que o hash corresponda aos mesmos bytes
enviados ao storage.

Reutilizar os mecanismos de confirmação
de armazenamento do RF015 e RF017.

Não executar novamente o FFmpeg para calcular o hash.

### 6.3 Registros anteriores ao RF018

Vídeos existentes sem SHA-256 não deverão ser
considerados disponíveis para aprovação.

Permitir que originais já validados obtenham
o hash por meio da revalidação controlada existente.

Para resultados processados existentes,
prever preenchimento controlado do hash por leitura
do objeto vigente, sem nova transcodificação.

Não criar migração que transfira vídeos do S3
durante a atualização do schema.

Não executar atualização massiva de objetos
na inicialização da aplicação.

Utilizar procedimento explícito e documentado
para os registros sintéticos anteriores.

### 6.4 Limites da garantia

O SHA-256 identifica o conteúdo aprovado.

Não afirmar que a existência de um hash no banco
comprova, por si só, a integridade atual
do objeto remoto.

Preservar chaves exclusivas por versão.

Nunca sobrescrever o conteúdo de um objeto
já disponibilizado para aprovação.

A futura criptografia deverá verificar o conteúdo
recuperado contra o SHA-256 aprovado antes de
confirmar sua preservação.

## 7. Modelagem de persistência

Ampliar as entidades de mídia existentes para
persistir o SHA-256 e a identidade imutável
dos conteúdos finais.

Utilizar representação hexadecimal minúscula
com exatamente 64 caracteres para SHA-256.

Adicionar constraints correspondentes.

Criar a entidade DepositVideoApproval.

Tabela de referência:

deposit_video_approvals

Estrutura mínima:

| Campo | Tipo | Nullable |
| --- | --- | --- |
| id | UUID | Não |
| deposit_video_id | UUID | Não |
| deposit_video_processing_id | UUID | Sim |
| content_version_id | UUID | Não |
| source | String | Não |
| video_profile | String | Não |
| content_sha256 | String | Não |
| byte_size | Bigint | Não |
| approved_at | Timestamp | Não |
| created_at | Timestamp | Não |
| updated_at | Timestamp | Não |

Valores permitidos para source:

- original
- processed

Regras:

- UUID gerado pelo servidor.
- Uma aprovação vigente por DepositVideo.
- FK restritiva para DepositVideo.
- FK restritiva para processamento, quando aplicável.
- Identidade vinculada à versão exata do conteúdo.
- Tamanho maior que zero.
- Tamanho dentro do perfil técnico vigente.
- SHA-256 válido.
- Timestamp gerado pelo servidor em UTC.

Quando source = original:

- deposit_video_processing_id deve ser null.
- content_version_id deve identificar o original.

Quando source = processed:

- deposit_video_processing_id é obrigatório.
- content_version_id deve identificar o resultado
  específico da tentativa processada.

A aprovação deverá pertencer ao mesmo contexto
do depósito e da versão do vídeo.

Não permitir referência a processamento
de outro DepositVideo.

Não duplicar user_id se a titularidade puder ser
obtida pela associação permanente existente.

Não criar histórico permanente de aprovações
para rascunhos nesta etapa.

Não armazenar conteúdo binário no PostgreSQL.

## 8. Estado da aprovação

Manter o estado do depósito como draft.

Não introduzir estado paid, sealed ou preserved.

A aprovação será representada pela existência
de uma aprovação vigente e válida.

Expor approval_status com os valores:

- pending
- approved

Regras:

pending:

- Não existe aprovação válida para o conteúdo vigente.

approved:

- Existe aprovação vinculada à versão exata
  do conteúdo vigente e disponível.
- O vídeo não está expirado.
- O depósito permanece em estado autorizado.

Uma aprovação antiga não poderá ser reutilizada
para outro vídeo ou resultado de processamento.

A substituição deverá invalidar a aprovação
na mesma transação que altera a referência vigente.

Não utilizar somente um booleano aprovado
sem identidade do conteúdo correspondente.

## 9. Endpoint de consulta do vídeo

GET /api/v1/deposits/:deposit_id/video

Preservar os campos introduzidos anteriormente.

Adicionar:

- approval_status
- approval
- preview

O objeto preview deverá ser null quando não
existir conteúdo apto à reprodução.

Exemplo conceitual:

{
  "id": "<video_uuid>",
  "deposit_id": "<deposit_uuid>",
  "status": "validated",
  "video_profile": "video-profile-v1-dev",
  "compatibility_status": "compatible",
  "ready_for_preview": true,
  "approval_status": "pending",
  "approval": null,
  "preview": {
    "content_version_id": "<content_uuid>",
    "source": "original",
    "content_type": "video/mp4",
    "byte_size": 28500000,
    "duration_ms": 58000,
    "width": 1920,
    "height": 1080,
    "frame_rate": 29.97,
    "content_sha256": "<sha256_hex>",
    "url": "/api/v1/deposits/<deposit_uuid>/video/preview"
  }
}

ready_for_preview somente será true quando existir
um conteúdo identificado, tecnicamente aprovado,
não expirado e apto à reprodução.

Os campos do objeto preview deverão representar
o arquivo final selecionado.

Quando existir processamento concluído,
não retornar metadados do original como se fossem
metadados do resultado final.

A aprovação não deverá expor:

- storage_key.
- Credenciais.
- Caminhos internos.
- URLs diretas do SeaweedFS.
- Tokens de infraestrutura.

## 10. Endpoint de pré-visualização

Implementar:

GET /api/v1/deposits/:deposit_id/video/preview

Disponibilizar também HEAD no mesmo caminho.

A reprodução deverá ser autenticada
pela sessão normal existente.

Exigir:

- Sessão normal elegível.
- Titularidade do depósito.
- Depósito em draft.
- Vídeo vigente.
- Vídeo não expirado.
- Conteúdo apto à reprodução.

A suspensão da participação comercial da cápsula
não deverá, por si só, impedir o titular de conferir
um vídeo temporário já recebido.

A aprovação comercial será tratada separadamente.

Não permitir acesso administrativo ao conteúdo.

Não utilizar token na query string.

Não emitir URLs públicas ou pré-assinadas
neste RF.

## 11. Entrega do conteúdo em streaming

Implementar transferência incremental de bytes
do storage para a resposta HTTP.

Não utilizar métodos que carreguem todo o objeto
em memória antes de iniciar a resposta.

Não criar uma cópia local completa apenas para
reproduzir uma pequena parte do vídeo.

A API deverá solicitar ao S3 somente o intervalo
de bytes necessário quando houver Range.

Utilizar buffer limitado.

Valor inicial de referência:

64 KiB por bloco de transferência,
configurável por ambiente.

Garantir encerramento da leitura remota
quando o cliente desconectar.

Não manter uma transação PostgreSQL aberta
durante a transferência do conteúdo.

Não manter lock de depósito ou vídeo durante
toda a reprodução.

Evitar retenção desnecessária de conexões
PostgreSQL durante o streaming.

Não introduzir fila de processamento
para reproduzir vídeos existentes.

## 12. Suporte a HTTP Range

Suportar os seguintes formatos:

- Range: bytes=0-1023
- Range: bytes=1024-
- Range: bytes=-1024

### 12.1 GET sem Range

Retornar HTTP 200.

Entregar o conteúdo completo em fluxo.

Incluir:

- Content-Type: video/mp4
- Content-Length: tamanho total
- Accept-Ranges: bytes

### 12.2 GET com Range válido

Retornar HTTP 206.

Incluir:

- Content-Type: video/mp4
- Accept-Ranges: bytes
- Content-Range
- Content-Length: quantidade de bytes retornados

Exemplo:

Arquivo de 1.000.000 bytes.

Range: bytes=0-999

Resultado:

HTTP 206
Content-Range: bytes 0-999/1000000
Content-Length: 1000

Entregar exatamente os bytes solicitados.

Não responder com o vídeo completo para
um Range simples válido.

### 12.3 Range fora do tamanho

Quando o início solicitado estiver além
do último byte:

Retornar HTTP 416.

Incluir:

Content-Range: bytes */<tamanho_total>

### 12.4 Range com final acima do tamanho

Ajustar o final ao último byte existente.

Retornar HTTP 206.

### 12.5 Suffix Range

Quando o cliente solicitar os últimos N bytes,
retornar os bytes correspondentes.

Se N for maior que o tamanho total,
retornar todos os bytes existentes com HTTP 206.

### 12.6 Range malformado

Para Range malformado ou unidade não suportada,
ignorar o cabeçalho e aplicar GET normal com 200.

### 12.7 Múltiplos intervalos

Não implementar multipart/byteranges neste RF.

Quando a solicitação contiver múltiplos intervalos,
ignorar o Range e retornar 200 em fluxo.

Documentar esse comportamento.

Não concatenar intervalos distintos como se
fossem uma única resposta parcial.

### 12.8 HEAD

HEAD deverá aplicar a mesma autorização
e seleção do conteúdo.

Retornar os metadados HTTP correspondentes
a um GET completo, sem corpo binário.

Não transferir o vídeo do S3 para responder HEAD.

Ignorar o cabeçalho Range em HEAD.

## 13. Identidade HTTP e continuidade de reprodução

Utilizar um ETag HTTP forte derivado do SHA-256
do conteúdo selecionado.

Não expor o ETag interno do provedor S3.

Exemplo conceitual:

ETag: "<sha256_hex>"

Suportar If-Range quando utilizar ETag:

- Se corresponder ao conteúdo vigente, aplicar Range.
- Se não corresponder, retornar 200 com o conteúdo
  vigente completo.

O cliente deverá poder detectar alterações
na versão do vídeo entre solicitações.

O frontend futuro deverá reiniciar a reprodução
quando a identidade do conteúdo mudar.

Não misturar bytes de versões diferentes
na mesma resposta HTTP.

Uma resposta iniciada deverá permanecer vinculada
ao objeto selecionado naquela solicitação.

Não consultar repetidamente a referência vigente
durante cada bloco transferido.

Novas solicitações deverão sempre reavaliar
autorização, identidade e expiração.

Uma substituição não deverá garantir interrupção
instantânea de bytes já enviados ao cliente.

Documentar essa limitação.

## 14. Cabeçalhos de segurança

As respostas de pré-visualização deverão incluir:

- Cache-Control: private, no-store
- X-Content-Type-Options: nosniff
- Content-Type: video/mp4
- Accept-Ranges: bytes
- ETag correspondente ao conteúdo selecionado

Utilizar Content-Disposition inline
sem nome original fornecido pelo usuário.

Não incluir dados pessoais nos cabeçalhos.

Preservar a política de CORS existente.

Quando necessário para a integração do frontend,
expor de forma explícita:

- Content-Length.
- Content-Range.
- Accept-Ranges.
- ETag.

Não utilizar origem CORS curinga
com credenciais de sessão.

Não permitir incorporação por origens
não autorizadas.

Não implementar proteção DRM.

Não afirmar que a reprodução no navegador
impede tecnicamente a cópia dos bytes recebidos.

O bloqueio de download após selamento pertence
ao fluxo futuro de autorização de conteúdo.

## 15. Limites operacionais da reprodução

Configurações iniciais para DEV e TEST:

| Parâmetro | Valor |
| --- | --- |
| Buffer por bloco | 64 KiB |
| Tamanho máximo do conteúdo | 40.000.000 bytes |
| Timeout de conexão S3 | Reutilizar RF003 |
| Timeout de leitura S3 | Reutilizar RF003 |
| Prazo total inicial por resposta | 180 segundos |
| Conteúdo em cache compartilhado | Proibido |

Os limites são configuráveis e provisórios.

Não vincular a capacidade ao hardware
de referência de 8 núcleos e 16 GB.

Não introduzir gerenciador distribuído
de sessões de streaming.

Reutilizar mecanismos existentes de proteção
contra frequência abusiva, se aplicáveis
sem prejudicar o funcionamento de HTTP Range.

Não aplicar limites por quantidade de solicitações
que impeçam buscas normais dentro do vídeo.

Registrar a necessidade de homologar:

- Conexões simultâneas.
- Consumo de threads do Puma.
- Largura de banda.
- Clientes lentos.
- Desconexões.
- Timeouts.
- Limites de memória.
- Impacto sobre as demais rotas da API.

## 16. Tratamento de falhas de reprodução

Antes de iniciar o envio dos cabeçalhos:

| Situação | HTTP |
| --- | --- |
| Sessão inválida | 401 |
| Depósito inexistente ou de terceiro | 404 |
| Vídeo inexistente ou expirado | 404 |
| Vídeo não disponível para preview | 409 |
| Depósito em estado incompatível | 409 |
| Objeto remoto indisponível | 503 |
| Objeto referenciado ausente | 503 |
| Tamanho remoto divergente | 503 |
| Range fora do tamanho | 416 |

Utilizar códigos de erro normalizados
compatíveis com o contrato existente.

A ausência de objeto referenciado deverá
ser tratada como inconsistência operacional.

Não retornar 404 de storage como se fosse
ausência normal de vídeo no banco.

Se ocorrer falha após início da transferência:

- Encerrar a resposta.
- Fechar a conexão de leitura remota.
- Registrar código de erro normalizado.
- Não tentar enviar JSON após o início
  de uma resposta binária.
- Não reiniciar automaticamente o streaming
  sobre outro objeto.

Não apagar referências ou aprovações
automaticamente por falha transitória de leitura.

Não realizar fallback para o original quando
o resultado processado estiver indisponível.

## 17. Aprovação explícita

Implementar:

POST /api/v1/deposits/:deposit_id/video/approval

Corpo JSON obrigatório:

{
  "content_version_id": "<content_uuid>",
  "content_sha256": "<sha256_hex>"
}

Esses valores representam a versão que o titular
confirma ter conferido.

O servidor deverá comparar os valores recebidos
com a identidade do conteúdo final vigente.

Não utilizar os valores enviados pelo cliente
para preencher diretamente a aprovação.

Persistir os valores obtidos do backend
após confirmar sua correspondência.

Exigir:

- Sessão normal elegível.
- Titularidade.
- Origem autorizada.
- CSRF.
- Depósito em draft.
- Vídeo não expirado.
- Conteúdo apto à reprodução.
- Identidade correspondente.
- Elegibilidade atual da cápsula para participação.

Não aprovar automaticamente um vídeo
por concluir o processamento.

Não aprovar automaticamente em função de GET,
HEAD ou conclusão de transferência.

Não exigir prova artificial de reprodução
integral do vídeo.

A aprovação representa uma ação explícita
do titular, e não comprovação técnica
de que assistiu a todos os segundos.

## 18. Fluxo transacional da aprovação

Executar:

1. Autenticar o titular.
2. Localizar o depósito autorizado.
3. Identificar a versão final selecionada.
4. Confirmar os metadados e a disponibilidade
   do objeto remoto antes da transação de escrita.
5. Iniciar transação PostgreSQL.
6. Adquirir lock da cápsula conforme RF014.
7. Adquirir lock do depósito.
8. Confirmar elegibilidade comercial atual.
9. Confirmar que o depósito está em draft.
10. Confirmar que o vídeo continua vigente.
11. Confirmar que o conteúdo não expirou.
12. Reavaliar a identidade exata do conteúdo final.
13. Comparar content_version_id e content_sha256
    com a solicitação do titular.
14. Criar a aprovação ou retornar aprovação
    vigente idempotente.
15. Confirmar a transação.
16. Executar limpeza elegível do original excedente
    após o commit, conforme seção correspondente.
17. Retornar o resultado da aprovação.

Não manter locks durante operações S3.

Não recalcular o SHA-256 em cada solicitação
de aprovação.

Não aprovar uma versão substituída durante
a operação externa de verificação do storage.

Manter a ordem de aquisição de locks
compatível com RF014 a RF017.

## 19. Idempotência

A primeira aprovação válida deverá retornar 201.

Uma nova solicitação para a mesma identidade
já aprovada deverá retornar 200.

Preservar:

- UUID da aprovação.
- approved_at.
- Identidade do conteúdo.
- SHA-256 aprovado.

Não gerar registros duplicados.

Duas aprovações simultâneas para a mesma versão
deverão resultar em uma única aprovação vigente.

Quando a identidade enviada não corresponder
ao conteúdo atual:

Retornar HTTP 409.

Código:

video_version_changed

Não aprovar automaticamente a nova versão.

O titular deverá consultar e confirmar
a identidade atualizada.

## 20. Resposta da aprovação

Exemplo:

{
  "id": "<approval_uuid>",
  "deposit_video_id": "<video_uuid>",
  "content_version_id": "<content_uuid>",
  "source": "processed",
  "video_profile": "video-profile-v1-dev",
  "content_sha256": "<sha256_hex>",
  "byte_size": 28500000,
  "approved_at": "2026-12-13T12:00:00Z",
  "expires_at": "2026-12-14T11:30:00Z",
  "approval_status": "approved"
}

O expires_at deverá ser obtido da versão vigente.

Não criar novo prazo em função da aprovação.

Não iniciar pagamento.

Não criptografar o vídeo.

Não alterar o estado draft do depósito.

Não alterar commercial_available.

## 21. Consulta da aprovação

Implementar:

GET /api/v1/deposits/:deposit_id/video/approval

Retornar HTTP 200 quando existir
aprovação vigente.

Retornar HTTP 404 quando:

- O depósito não existir.
- O depósito pertencer a outro usuário.
- O vídeo não existir.
- O vídeo estiver expirado.
- Não existir aprovação vigente.

Não expor aprovações de versões substituídas.

A indisponibilidade transitória do storage
não deverá apagar o registro da aprovação.

A consulta da aprovação não deverá realizar
download ou verificação integral do vídeo.

## 22. Revogação da aprovação

Implementar:

DELETE /api/v1/deposits/:deposit_id/video/approval

Permitir revogação enquanto:

- O depósito estiver em draft.
- Não existir compromisso financeiro.
- A aprovação pertencer ao conteúdo vigente.
- O vídeo não estiver expirado.

Neste RF, não existe fluxo financeiro habilitado.

Preservar as guardas existentes para DEV e TEST.

A revogação deverá:

- Remover a aprovação vigente.
- Preservar o conteúdo final.
- Preservar os metadados técnicos.
- Preservar expires_at.
- Retornar HTTP 204.

A repetição da revogação deverá retornar 204
quando o vídeo vigente existir, mas já não possuir
aprovação.

Retornar 404 para depósito inexistente,
de terceiro ou vídeo inexistente ou expirado.

Não iniciar novo processamento.

Não restaurar automaticamente o original
já descartado.

O titular poderá aprovar novamente o mesmo
conteúdo final enquanto ele permanecer elegível.

A integração futura de pagamentos deverá
impedir revogação após compromisso financeiro.

Registrar essa dependência em RT-033.

## 23. Descarte seguro do original processado

Consolidar para DEV e TEST o seguinte fluxo:

- Preservar o original enquanto o resultado
  processado ainda estiver sendo produzido.
- Preservar o original durante a conferência
  do resultado pelo titular.
- Descartar o original excedente após aprovação
  explícita do resultado processado.

Essa regra representa a conclusão do fluxo técnico
de descarte previsto na RN-009.

Documentar a interpretação para ratificação
na consolidação das regras oficiais.

### 23.1 Original compatível

Quando a aprovação utilizar source = original:

- Nunca excluir o objeto original.
- Não criar cópia adicional.
- O original representa o conteúdo final aprovado.

### 23.2 Resultado processado

Quando a aprovação utilizar source = processed:

- Preservar o resultado processado.
- Identificar exclusivamente a chave do original.
- Confirmar a aprovação do resultado.
- Confirmar a existência do resultado remoto.
- Confirmar que original e resultado possuem
  chaves diferentes.
- Confirmar ausência de execução ativa dependente
  daquele original.
- Excluir somente o objeto original excedente.

A exclusão deverá ocorrer após o commit
da aprovação.

Não excluir o original antes de confirmar
a aprovação do resultado.

Não utilizar o SHA-256 como chave S3.

Não apagar todos os objetos de um prefixo.

Não introduzir exclusão em cascata do banco
para controlar objetos S3.

## 24. Representação do original descartado

Adaptar DepositVideo para permitir a existência
dos metadados históricos da versão original,
mesmo após descarte físico do objeto.

Adicionar estado explícito de disponibilidade
do objeto original.

Nome de referência:

original_storage_status

Valores:

- available
- discard_pending
- discarded

Adicionar timestamp:

original_discarded_at

Regras:

available:

- Objeto original é a referência disponível.
- Pode ser utilizado pelos fluxos permitidos.

discard_pending:

- O resultado processado foi aprovado.
- O original está marcado para descarte.
- Não deverá ser utilizado para nova validação
  ou processamento.

discarded:

- Exclusão confirmada ou ausência confirmada.
- original_discarded_at obrigatório.

Preservar os metadados originais necessários
ao relacionamento com o processamento.

A ausência física de original discarded
não representa falha de armazenamento.

Não remover DepositVideo apenas porque
o objeto original foi descartado.

Não permitir que a exclusão do original
invalide a FK do resultado processado.

Adaptar as rotinas existentes para reconhecer
essa condição.

## 25. Falha durante descarte do original

Se a exclusão falhar:

- Preservar a aprovação.
- Preservar o resultado processado.
- Manter original_storage_status = discard_pending.
- Registrar ocorrência normalizada.
- Permitir recuperação segura posterior.

Se a resposta S3 for indeterminada:

- Não afirmar que o original foi descartado.
- Manter discard_pending.
- Confirmar a ausência do objeto antes de
  alterar o estado para discarded.

Não cancelar a aprovação por falha na exclusão
de uma cópia original excedente.

Não iniciar um novo serviço de reconciliação.

Utilizar procedimento de recuperação existente
ou adaptá-lo de forma mínima.

A limpeza periódica permanece em RT-037.

## 26. Substituição do vídeo

Preservar o PUT introduzido no RF015.

A substituição bem-sucedida deverá:

1. Armazenar o novo vídeo com nova identidade.
2. Confirmar a gravação.
3. Adquirir os locks existentes.
4. Confirmar a elegibilidade.
5. Invalidar a aprovação anterior.
6. Invalidar processamento anterior.
7. Alterar a referência vigente.
8. Confirmar a transação.
9. Limpar objetos antigos elegíveis após o commit.

A substituição deverá invalidar a aprovação
na mesma transação da troca de referência.

Não transferir aprovação para o novo vídeo,
mesmo quando o SHA-256 coincidir.

O novo vídeo possui uma nova versão.

Caso o novo upload falhe:

- Preservar a referência anterior.
- Preservar a aprovação anterior.
- Preservar o resultado anterior.
- Não alterar o prazo anterior.

Quando o original anterior já estiver descartado,
a substituição não deverá falhar exclusivamente
em razão de sua ausência física.

Não tentar restaurar o original descartado.

## 27. Concorrência

Comprovar os seguintes comportamentos:

### Aprovação versus substituição

Se a substituição vencer primeiro:

- A aprovação antiga retorna 409.
- A nova versão permanece sem aprovação.

Se a aprovação vencer primeiro:

- Ela poderá ser confirmada.
- A substituição posterior invalida essa aprovação.
- A nova versão permanece sem aprovação.

### Aprovação versus aprovação

- Uma única aprovação vigente.
- A segunda operação equivalente retorna 200.

### Aprovação versus expiração

- Não confirmar aprovação após expires_at.
- Não renovar o prazo de retenção.

### Aprovação versus suspensão administrativa

- Utilizar o lock da cápsula existente.
- Reavaliar elegibilidade na transação.
- Impedir nova aprovação quando a suspensão
  tiver sido efetivada primeiro.

### Revogação versus descarte

- A revogação preserva o resultado final.
- Não tentar recuperar o original descartado.
- Um original marcado para descarte não poderá
  voltar a alimentar novos processamentos.

### Descarte versus substituição

- Cada operação remove somente objetos pertencentes
  à versão que lhe corresponde.
- A limpeza antiga não poderá excluir conteúdo
  da nova versão.

Não introduzir locks distribuídos.

Utilizar transações PostgreSQL curtas.

## 28. Permissões PostgreSQL

Revisar a matriz existente.

### Processo público

Permitir somente os acessos necessários para:

- Consultar conteúdo final e seus metadados.
- Criar aprovação.
- Consultar aprovação.
- Revogar aprovação.
- Invalidar aprovação durante substituição.
- Coordenar descarte permitido do original.

Não conceder UPDATE irrestrito nas entidades
de vídeo, processamento ou aprovação.

A aprovação não poderá ter sua identidade,
SHA-256 ou timestamp alterados depois de criada.

Uma nova aprovação exige nova operação autorizada.

### Worker

Permitir persistência dos hashes e identidades
gerados durante validação e processamento.

Não conceder ao worker de mídia autorização
para aprovar vídeos em nome do titular.

### Administração

Não conceder acesso ao conteúdo dos vídeos.

Não criar permissões administrativas
de aprovação, revogação ou reprodução.

### Verificação

Testar operações reais sob os cinco papéis
PostgreSQL existentes.

Preservar partial_inserts e os mecanismos
introduzidos no RF016.

Não ampliar privilégios apenas para contornar
comportamentos do Active Record.

## 29. Permissões S3

Reutilizar as identidades existentes sempre
que forem suficientes.

O processo responsável pela reprodução precisa
somente recuperar os objetos temporários
autorizados pelo domínio da aplicação.

Não conceder permissões de escrita ou exclusão
exclusivamente para permitir streaming.

Reutilizar a identidade de leitura do bucket
temporário quando sua utilização pelo processo
público for compatível com a segregação existente.

Não disponibilizar credenciais S3 ao cliente.

Preservar a separação entre:

- Vídeos originais.
- Resultados processados.
- Capas comerciais.
- Storage genérico.
- Futuras memórias seladas.

O descarte do original deverá utilizar
a identidade já autorizada para essa operação.

Não ampliar o escopo da credencial de processamento
para apagar originais.

Não conceder acesso ao processo administrativo.

Não introduzir credenciais redundantes
sem uma necessidade demonstrada.

## 30. Privacidade e logs

Não registrar:

- Conteúdo binário.
- Nome original.
- Metadados pessoais.
- Caminhos privados.
- Chaves S3.
- Credenciais.
- Cookies.
- Tokens de sessão.
- Corpo integral das solicitações.
- Hash completo do conteúdo em logs operacionais.

Registrar somente informações necessárias:

- UUID do vídeo.
- UUID da versão.
- UUID da aprovação, quando aplicável.
- Código normalizado da operação.
- Resultado.
- Identificador de correlação.
- Duração operacional, quando útil.

Não registrar cada bloco transferido.

Não criar tabela de histórico de reprodução.

Não registrar a posição assistida pelo usuário.

Não implementar rastreamento de comportamento
durante a reprodução.

## 31. Endpoints consolidados

| Método | Caminho | Finalidade |
| --- | --- | --- |
| GET | /api/v1/deposits/:deposit_id/video | Metadados, preview e aprovação |
| GET | /api/v1/deposits/:deposit_id/video/preview | Reprodução privada |
| HEAD | /api/v1/deposits/:deposit_id/video/preview | Metadados HTTP |
| POST | /api/v1/deposits/:deposit_id/video/approval | Aprovar conteúdo |
| GET | /api/v1/deposits/:deposit_id/video/approval | Consultar aprovação |
| DELETE | /api/v1/deposits/:deposit_id/video/approval | Revogar aprovação |

Preservar os endpoints dos RF015, RF016 e RF017.

Atualizar a lista de rotas públicas esperadas
antes da primeira regressão completa.

Não disponibilizar rotas equivalentes
na API administrativa.

## 32. Códigos de erro

Utilizar os padrões existentes de resposta.

Códigos adicionais previstos:

- video_preview_unavailable
- video_version_changed
- video_not_approvable
- video_content_identity_unavailable
- video_storage_unavailable
- video_storage_object_missing
- video_storage_size_mismatch
- video_approval_unavailable
- video_approval_conflict
- original_discard_failed

Não retornar detalhes internos do PostgreSQL,
SeaweedFS, filesystem ou SDK.

Não expor códigos internos de infraestrutura
quando já existir equivalente normalizado
no contrato da API.

## 33. Testes obrigatórios

### 33.1 Seleção do conteúdo final

Comprovar:

- Original compatible selecionado.
- Resultado processed selecionado.
- Original incompatível não disponibilizado.
- Processamento incompleto não disponibilizado.
- Vídeo rejeitado não disponibilizado.
- Vídeo expirado não disponibilizado.
- Ausência de fallback indevido para original.
- Metadados correspondentes ao conteúdo final.

### 33.2 Streaming e Range

Comprovar:

- GET completo com 200.
- HEAD sem corpo.
- Range fechado com 206.
- Range aberto com 206.
- Suffix Range com 206.
- Range fora do tamanho com 416.
- Ajuste do final acima do tamanho.
- Range malformado ignorado.
- Múltiplos ranges ignorados.
- Content-Length correto.
- Content-Range correto.
- Correspondência exata dos bytes.
- If-Range com identidade correspondente.
- If-Range com identidade diferente.
- Ausência de download integral para Range simples.
- Encerramento após desconexão do cliente.
- Tratamento de falha durante streaming.

### 33.3 Autenticação e isolamento

Comprovar:

- Bloqueio sem sessão.
- Bloqueio de usuários inelegíveis.
- Bloqueio de depósitos de terceiros.
- 404 uniforme.
- Bloqueio da API administrativa.
- Ausência de acesso anônimo aos objetos.
- Ausência de URLs públicas.
- Ausência de credenciais nas respostas.
- Cache-Control privado e no-store.

### 33.4 Integridade

Comprovar:

- SHA-256 correto do original.
- SHA-256 correto do resultado processado.
- Preservação da identidade da versão.
- Identidades diferentes para novas versões.
- Rejeição de hash divergente.
- Rejeição de content_version_id divergente.
- Ausência de uso do ETag S3 como SHA-256.
- Ausência de aprovação sem identidade completa.

### 33.5 Aprovação

Comprovar:

- Aprovação de original compatível.
- Aprovação de resultado processado.
- Retorno 201 na primeira aprovação.
- Retorno 200 na repetição equivalente.
- Preservação de approved_at.
- Bloqueio de aprovação concorrente obsoleta.
- Ausência de aprovação automática.
- Revogação com 204.
- Reaprovação do conteúdo vigente.
- Invalidação após substituição.
- Preservação da aprovação se o upload falhar.

### 33.6 Descarte do original

Comprovar:

- Original compatível preservado.
- Original processado preservado antes da aprovação.
- Original excedente descartado após aprovação.
- Resultado aprovado preservado.
- Falha de exclusão mantém discard_pending.
- Exclusão confirmada gera discarded.
- Ausência física de original descartado
  não impede consulta ou reprodução do resultado.
- Revogação não restaura o original.
- Substituição funciona após descarte.
- Limpeza antiga não afeta novas versões.

### 33.7 Concorrência e segurança

Comprovar:

- Aprovação simultânea.
- Aprovação versus substituição.
- Aprovação versus suspensão.
- Aprovação versus expiração.
- Descarte versus substituição.
- Ausência de transações abertas durante streaming.
- Privilégios PostgreSQL reais.
- Privilégios S3 reais.
- Ausência de dados privados nos logs.

## 34. Jornada integrada obrigatória

Utilizar:

- API HTTP real.
- PostgreSQL.
- SeaweedFS.
- Solid Queue.
- Worker.
- FFprobe.
- FFmpeg quando necessário.

Não utilizar mocks nas jornadas integradas.

### Jornada A — Original compatível

1. Autenticar titular.
2. Criar depósito.
3. Enviar MP4 sintético compatível.
4. Aguardar validação.
5. Consultar identidade do conteúdo.
6. Executar HEAD.
7. Executar GET com Range.
8. Comparar bytes retornados com o original.
9. Executar GET completo.
10. Confirmar SHA-256.
11. Aprovar o conteúdo.
12. Consultar aprovação.
13. Repetir aprovação e confirmar idempotência.
14. Confirmar preservação do objeto original.
15. Revogar aprovação.
16. Confirmar disponibilidade do conteúdo.

### Jornada B — Resultado processado

1. Criar depósito.
2. Enviar vídeo sintético que exija processamento.
3. Aguardar validação.
4. Solicitar processamento.
5. Aguardar estado processed.
6. Consultar identidade do resultado.
7. Confirmar existência do original e resultado.
8. Reproduzir o resultado via HTTP Range.
9. Comparar bytes e SHA-256.
10. Aprovar o resultado.
11. Confirmar preservação do resultado.
12. Confirmar exclusão do original excedente.
13. Consultar aprovação.
14. Reproduzir novamente o resultado.
15. Revogar aprovação.
16. Confirmar preservação do resultado.

### Jornada C — Substituição e privacidade

1. Aprovar um vídeo.
2. Enviar nova versão.
3. Confirmar invalidação da aprovação anterior.
4. Tentar aprovar a identidade antiga.
5. Confirmar HTTP 409.
6. Consultar a nova identidade.
7. Confirmar ausência de aprovação automática.
8. Tentar reprodução por outro usuário.
9. Confirmar HTTP 404.
10. Confirmar ausência de acesso administrativo.

Comprovar em todas as jornadas:

- Expiração não renovada pela reprodução
  ou aprovação.
- Depósito permanecendo draft.
- commercial_available igual a false.
- Ausência de dados privados nos logs.

Utilizar arquivos sintéticos pequenos.

Não marcar o RF como concluído caso alguma
jornada obrigatória permaneça sem comprovação.

## 35. Estratégia de testes e eficiência

Seguir AGENTS.md.

Antes da regressão completa:

- Atualizar as rotas públicas esperadas.
- Atualizar a guarda de schema das operações
  administrativas introduzidas nos RF012 a RF014.
- Preservar RT-033 e as restrições comerciais.
- Preparar banco de testes com estado conhecido.
- Garantir limpeza correta das fixtures.
- Verificar aliases Docker.
- Verificar permissões de escrita do schema dump.
- Aplicar migrations e grants.
- Utilizar fixtures com codecs conhecidos.

Executar testes direcionados durante
a implementação.

Executar regressão padrão após estabilização.

Validar:

- Migration.
- Rollback seguro.
- Schema dump.
- Grants.
- OpenAPI.
- RuboCop.
- Brakeman.
- Integração real S3.
- Jornadas HTTP.

Não executar novos builds Docker se nenhuma
dependência ou componente da imagem for alterado.

Não modificar FFmpeg, FFprobe ou sandbox
exclusivamente para implementar a reprodução.

Não repetir suítes especializadas de mídia
já aprovadas sem impacto demonstrável,
além da regressão padrão e das verificações
diretamente afetadas.

Preservar todas as verificações obrigatórias
da CI.

## 36. Fora do escopo

Não implementar:

- Interface Web.
- Player visual.
- Aplicativos Android e iOS.
- Processamento no navegador.
- Nova compressão de vídeo.
- HLS.
- DASH.
- DRM.
- CDN de vídeos privados.
- URLs pré-assinadas.
- Streaming adaptativo.
- WebSocket.
- SSE.
- Pagamentos.
- Selamento.
- Criptografia.
- Gestão de chaves.
- Gestão de nonces.
- Mensagens privadas.
- Preservação redundante.
- Limpeza automática periódica.
- Abertura antecipada.
- Reprodução de memórias seladas.
- Download de memórias abertas.
- Monitoramento de comportamento do usuário.
- Novos serviços externos.
- Refatorações não relacionadas.

Não iniciar o RF019.

## 37. Documentação

Atualizar somente os documentos afetados:

- Schema.
- Modelos e relacionamentos.
- Matriz de privilégios PostgreSQL.
- Contrato OpenAPI.
- Documentação do storage.
- Operação DEV.
- Procedimento de recuperação.
- Backlog técnico.
- CHANGELOG.
- README.
- docs/rf/RF018.md.

Documentar:

- Seleção do conteúdo final.
- Identidade imutável da versão.
- Cálculo do SHA-256.
- Reprodução privada com HTTP Range.
- Aprovação explícita.
- Idempotência.
- Revogação.
- Substituição.
- Descarte do original.
- Limitações operacionais.
- Integração futura com criptografia e pagamentos.

Preservar:

- PD-10.
- RT-032.
- RT-033.
- RT-037.
- RT-038.

Registrar no backlog, sem duplicidade:

- Homologação de streaming e conexões simultâneas.
- Capacidade de largura de banda.
- Comportamento de clientes lentos.
- Privacidade dos metadados incorporados.
- Revisão das licenças FFmpeg/libx264.
- Compatibilidade do kernel com o sandbox.

Não alterar decisões oficiais pendentes
sem aprovação.

## 38. Relatório final

Apresentar:

- Resumo da implementação.
- Modelagem introduzida.
- Endpoints.
- Identidade do conteúdo final.
- Estratégia de SHA-256.
- Implementação de HTTP Range.
- Comportamento de streaming.
- Aprovação e revogação.
- Descarte do original.
- Privilégios PostgreSQL e S3.
- Resultado das três jornadas integradas.
- Testes executados.
- Falhas e respectivas correções.
- Limitações.
- Pendências.
- Critérios de aceitação.
- Versão resultante.

Informar, quando disponível:

- Quantidade de regressões completas.
- Quantidade de rodadas direcionadas.
- Quantidade de builds Docker.
- Quantidade de containers temporários.
- Quantidade de jornadas reais.
- Motivos das reexecuções relevantes.

Não criar instrumentação adicional
exclusivamente para coletar essas métricas.

Não iniciar o próximo RF.