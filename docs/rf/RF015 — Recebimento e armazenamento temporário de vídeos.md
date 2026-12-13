# RF015 — Recebimento e armazenamento temporário de vídeos

## 1. Objetivo

Implementar o recebimento, armazenamento temporário
privado e gerenciamento inicial dos vídeos associados
aos depósitos individuais criados no RF014.

Estabelecer a base para os futuros fluxos de validação
técnica, processamento, pré-visualização, aprovação,
criptografia e preservação.

Versão prevista: 0.15.0.

## 2. Referências

- PROJECT_SPECIFICATION.md
- ARCHITECTURE.md
- BUSINESS_RULES.md
- SECURITY.md
- PENDING_DECISIONS.md
- RF003 — Abstração de armazenamento.
- RF014 — Depósitos individuais.

Considerar especialmente RN-006, RN-007, RN-008,
RN-009, RN-010, RN-012 e RN-023.

Respeitar PD-10 e as demais decisões pendentes.

## 3. Diretrizes técnicas

Priorizar simplicidade, segurança e baixo consumo
de recursos da infraestrutura inicial.

Reutilizar a abstração S3 implementada no RF003,
os mecanismos de autenticação do RF014 e os demais
componentes existentes.

Utilizar armazenamento privado compatível com S3.

O PostgreSQL deverá armazenar exclusivamente
metadados e referências aos arquivos.

Não armazenar vídeos no PostgreSQL.

Não introduzir novos serviços, dependências relevantes
ou alterações arquiteturais sem aprovação.

A implementação deverá permanecer restrita
a DEV e TEST, sem habilitação comercial.

## 4. Modelagem

Criar uma entidade DepositVideo associada
ao depósito individual.

Estrutura mínima:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| deposit_id | UUID | Sim |
| storage_key | String | Sim |
| byte_size | Bigint | Sim |
| content_type | String | Sim |
| status | String | Sim |
| uploaded_at | Timestamp | Sim |
| expires_at | Timestamp | Sim |
| created_at | Timestamp | Sim |
| updated_at | Timestamp | Sim |

Cada depósito poderá possuir somente um vídeo
temporário ativo por vez.

O UUID do vídeo deverá ser gerado pelo servidor.

Utilizar foreign keys, constraints e índices
necessários ao comportamento implementado.

Não criar tabelas adicionais para processamento,
histórico de versões ou auditoria de mídia
sem necessidade demonstrada.

O estado do vídeo deverá permanecer independente
do estado do depósito.

Implementar inicialmente o estado uploaded,
representando recebimento e armazenamento concluídos,
sem aprovação ou validação técnica definitiva.

Não antecipar estados pertencentes aos próximos RFs.

## 5. Recebimento do vídeo

Disponibilizar upload autenticado associado
a um depósito existente.

Validar:

- Sessão normal elegível.
- Titularidade do depósito.
- Estado draft do depósito.
- Elegibilidade atual da cápsula para participação.
- Existência do arquivo recebido.
- Arquivo não vazio.
- Limite técnico de upload.
- Compatibilidade básica com conteúdo de vídeo.

Não confiar exclusivamente na extensão do arquivo
ou no Content-Type informado pelo cliente.

Rejeitar arquivos evidentemente incompatíveis.

A validação técnica completa de duração, codecs,
resolução, integridade e demais características
será implementada na etapa correspondente.

Nenhum arquivo recebido neste RF deverá ser
considerado tecnicamente aprovado.

Não executar compressão, conversão, FFmpeg
ou FFprobe durante o upload deste RF.

## 6. Limites técnicos

A PD-10 permanece pendente.

Para esta implementação, utilizar inicialmente
o limite técnico existente de 64 MiB da abstração
de armazenamento do RF003.

Não ampliar esse limite sem justificativa
e aprovação.

O limite deverá ser aplicado tanto na recepção HTTP
quanto na operação de armazenamento.

Evitar carregar integralmente o arquivo em memória.

Utilizar leitura e transferência em fluxo,
reutilizando os mecanismos existentes.

Rejeitar uploads acima do limite antes de iniciar
o armazenamento, sempre que possível.

Garantir o limite efetivo mesmo quando o tamanho
declarado estiver ausente ou incorreto.

O limite de 64 MiB não constitui decisão definitiva
sobre o tamanho comercial dos vídeos originais
ou processados.

A duração máxima comercial permanece em 60 segundos,
mas sua validação efetiva pertence ao próximo
fluxo de validação técnica.

## 7. Armazenamento temporário

Utilizar o storage primário existente.

Manter isolamento explícito entre arquivos
temporários de clientes, imagens comerciais
e futuras memórias criptografadas.

Utilizar identificadores gerados pelo servidor
para as chaves de armazenamento.

Exemplo conceitual:

temporary/videos/<deposit_uuid>/<video_uuid>

Não utilizar nomes de arquivos enviados pelo usuário
como caminhos de armazenamento.

A configuração deverá impedir acesso anônimo
aos objetos temporários.

Não criar URLs públicas.

Não disponibilizar credenciais S3 ao navegador.

Não armazenar os vídeos em diretórios públicos
ou compartilhados com o Nginx de assets comerciais.

Não realizar replicação para o storage secundário
nesta etapa.

A redundância obrigatória será aplicada no fluxo
de preservação dos objetos criptografados.

## 8. Consistência do armazenamento

Confirmar o sucesso do armazenamento antes
de disponibilizar o vídeo como uploaded.

Não declarar sucesso quando a gravação falhar
ou apresentar resultado indeterminado.

Garantir consistência entre a referência persistida
e o objeto armazenado.

Reutilizar os mecanismos existentes de verificação
de gravação quando pertinentes.

Não introduzir um novo sistema de reconciliação
distribuída ou verificações repetitivas de integridade.

Em caso de falha entre armazenamento e persistência,
realizar a compensação segura quando possível.

Se a remoção compensatória não puder ser confirmada,
registrar a ocorrência sem conteúdo privado
e documentar sua recuperação.

Não excluir objetos que possam pertencer
a operações válidas ou concorrentes.

## 9. Substituição do vídeo

Permitir a substituição do vídeo temporário
enquanto o depósito estiver em draft e elegível.

Cada substituição deverá utilizar uma nova
chave de armazenamento.

Preservar o vídeo anterior caso o novo upload falhe.

Atualizar a referência somente após o armazenamento
bem-sucedido do novo arquivo.

Controlar substituições concorrentes para impedir
inconsistências, perda do vídeo válido ou referências
a objetos inexistentes.

Utilizar mecanismos transacionais PostgreSQL
e componentes existentes.

Evitar manter transações ou bloqueios de banco
abertos durante toda a transferência do arquivo.

A remoção da versão substituída deverá ser segura
e ocorrer somente após a confirmação da nova referência.

Não implementar histórico permanente de vídeos.

## 10. Prazo de armazenamento temporário

Registrar o prazo de expiração de 24 horas,
conforme RN-009.

Neste RF, utilizar como referência o momento
da conclusão bem-sucedida do upload.

O prazo deverá ser calculado pelo servidor
e persistido em UTC.

A substituição bem-sucedida cria um novo prazo
para o novo arquivo temporário.

Não permitir que o cliente altere diretamente
o prazo de expiração.

A limpeza automática definitiva será implementada
em requisito próprio, juntamente com as proteções
contra exclusão de conteúdo pago ou em conciliação.

Enquanto essa limpeza não existir, registrar
explicitamente a limitação operacional.

Não disponibilizar vídeos expirados como válidos
para operações posteriores.

A referência temporal adotada neste RF é uma
decisão técnica inicial, sujeita à revisão
no fluxo integrado de pagamento.

## 11. Endpoints

Implementar:

| Método | Endpoint | Finalidade |
| --- | --- | --- |
| PUT | /api/v1/deposits/:deposit_id/video | Enviar ou substituir vídeo |
| GET | /api/v1/deposits/:deposit_id/video | Consultar metadados do vídeo |

### 11.1 Upload

Utilizar multipart/form-data.

Aceitar somente o atributo de arquivo video.

Preservar autenticação, autorização, proteção
CSRF e validação de origem existentes.

Adequar os mecanismos HTTP existentes ao upload
multipart sem enfraquecer a segurança das demais rotas.

Retornar HTTP 201 na primeira gravação bem-sucedida
e HTTP 200 na substituição bem-sucedida.

Utilizar os padrões existentes de tratamento
de erros da API.

Distinguir adequadamente:

- Arquivo inválido.
- Limite de tamanho excedido.
- Depósito inexistente ou de terceiros.
- Depósito inelegível.
- Falha de armazenamento.
- Conflito de operação concorrente.

Não retornar detalhes internos do storage.

### 11.2 Consulta

Disponibilizar exclusivamente os metadados
do vídeo pertencente ao titular autenticado.

Não retornar o conteúdo binário neste endpoint.

Depósitos inexistentes e pertencentes a terceiros
deverão produzir a mesma resposta 404.

Retornar 404 quando não existir vídeo associado.

## 12. Contrato de resposta

Disponibilizar:

- id
- deposit_id
- byte_size
- content_type
- status
- uploaded_at
- expires_at

Não expor:

- storage_key.
- Nome original do arquivo.
- Caminhos internos.
- Credenciais.
- URLs públicas.
- Informações de outros usuários.

Utilizar Cache-Control: no-store.

Não incluir o corpo do upload, metadados pessoais
do arquivo ou seu conteúdo em logs e telemetria.

## 13. Segurança e isolamento

Os arquivos recebidos representam conteúdo privado
dos clientes, mesmo antes do selamento.

Preservar:

- Isolamento entre usuários.
- Autorização baseada na titularidade.
- Separação entre API pública e administrativa.
- Menor privilégio no PostgreSQL e no storage.
- Ausência de acesso administrativo rotineiro
  ao conteúdo dos vídeos.
- Ausência de acesso anônimo aos objetos.

O processo administrativo não deverá adquirir
permissões de leitura dos vídeos temporários.

Garantir que o processo responsável pelo upload
possua somente os privilégios necessários.

Não conceder acesso de exclusão ou sobrescrita
sobre futuras memórias seladas.

Utilizar armazenamento temporário privado
sem criptografia de aplicação nesta etapa DEV/TEST.

Não apresentar os vídeos recebidos como protegidos
pelo contrato criptográfico de preservação.

Nenhum conteúdo real de clientes deverá ser utilizado.

Não habilitar este fluxo comercialmente antes
da integração dos controles restantes.

## 14. Concorrência

Garantir consistência entre:

- Upload inicial.
- Substituição de vídeo.
- Operações administrativas sobre a cápsula.
- Elegibilidade do depósito.

Reutilizar os mecanismos do RF014 quando pertinentes.

Como a transferência pode demorar, reavaliar
a elegibilidade antes de confirmar a nova referência.

Não manter bloqueios desnecessários durante
operações externas de armazenamento.

Não introduzir Redis, bloqueios distribuídos,
filas ou novos processos exclusivamente
para este requisito.

## 15. Fora do escopo

- Processamento de vídeo no navegador.
- Compressão no servidor.
- Validação completa com FFmpeg/FFprobe.
- Definição definitiva de codecs e resolução.
- Pré-visualização e reprodução de vídeos.
- Aprovação do vídeo pelo usuário.
- Armazenamento de mensagens privadas.
- Criptografia de memórias.
- Gestão de chaves e nonces.
- Replicação para preservação definitiva.
- Pagamentos.
- Selamento.
- Limpeza automática periódica.
- Integração com fornecedores de produção.
- Upload multipart S3 em partes.
- Upload retomável.
- Alterações nas thumbnails.
- Refatorações não relacionadas.

Não antecipar funcionalidades dos próximos RFs.

## 16. Testes e critérios de aceitação

Criar ou atualizar os testes pertinentes.

Comprovar:

- Upload válido associado ao depósito do titular.
- Consulta privada dos metadados.
- Bloqueio para usuários não autenticados.
- Bloqueio de acesso a depósitos de terceiros.
- Bloqueio para depósitos ou cápsulas inelegíveis.
- Rejeição de arquivos vazios ou incompatíveis.
- Rejeição de arquivos acima do limite técnico.
- Armazenamento privado no SeaweedFS.
- Ausência de acesso anônimo.
- Ausência de armazenamento binário no PostgreSQL.
- Substituição bem-sucedida do vídeo.
- Preservação do vídeo anterior em caso de falha.
- Consistência em operações concorrentes.
- Registro correto do prazo de expiração.
- Tratamento de falhas do storage.
- Ausência de exposição de caminhos e credenciais.
- Isolamento dos privilégios envolvidos.
- Ausência de habilitação comercial.

Utilizar arquivos sintéticos e pequenos sempre
que suficientes para comprovar o comportamento.

Testar os limites de tamanho sem gerar arquivos
excessivamente grandes de forma desnecessária.

Executar testes direcionados durante a implementação.

Executar a regressão padrão após estabilizar
as alterações.

Realizar integração real com o storage primário
para comprovar as operações introduzidas.

Validar migrations, grants e contratos HTTP afetados.

Não repetir suítes especializadas de criptografia,
interoperabilidade ou preservação definitiva
quando suas garantias não forem afetadas.

Preservar as verificações obrigatórias da CI.

Reutilizar imagens Docker e ambientes existentes,
sempre que tecnicamente adequado.

## 17. Documentação

Atualizar somente a documentação afetada:

- Schema e relacionamentos.
- Matriz de privilégios.
- OpenAPI.
- Operação DEV e configuração de storage.
- Documentação do RF.
- CHANGELOG e versionamento.
- Backlog técnico, quando necessário.

Manter PD-10 pendente.

Registrar os limites provisórios adotados,
a ausência de validação técnica completa
e a necessidade de limpeza automática.

Não considerar o recebimento temporário
como preservação definitiva.

Não alterar decisões oficiais sem aprovação.

## 18. Relatório de entrega

Apresentar:

- Resumo da implementação.
- Estrutura de persistência.
- Endpoints implementados.
- Fluxo de armazenamento e substituição.
- Decisões técnicas relevantes.
- Arquivos alterados.
- Testes executados e resultados reais.
- Falhas encontradas e correções.
- Validações não executadas e justificativas.
- Riscos e limitações.
- Pendências remanescentes.
- Critérios de aceitação.
- Versão resultante.

Para acompanhamento da eficiência, informar,
quando disponível:

- Quantidade de execuções completas do RSpec.
- Quantidade de execuções direcionadas.
- Quantidade de builds Docker.
- Quantidade de containers temporários utilizados.
- Motivos das reexecuções relevantes.

Não criar mecanismos adicionais de instrumentação
exclusivamente para coletar essas métricas.

Não iniciar o RF016.