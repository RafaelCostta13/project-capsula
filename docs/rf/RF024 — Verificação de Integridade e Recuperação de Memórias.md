# RF024 — Verificação de Integridade e Recuperação de Memórias

## 1. Identificação

- Projeto: Capsule API.
- Requisito: RF024.
- Versão da aplicação: 0.24.0.
- Versão OpenAPI administrativo: 1.15.0.
- Versão OpenAPI público: 1.11.0.
- Dependência principal: RF023 concluído.
- Ambientes de implementação: DEV e TEST.

## 2. Objetivo

Implementar os mecanismos responsáveis pela verificação
contínua da integridade dos envelopes criptográficos
preservados e pela recuperação controlada da redundância.

O sistema deverá:

- Verificar a existência das cópias.
- Verificar a integridade dos envelopes.
- Identificar cópias ausentes ou corrompidas.
- Identificar indisponibilidades temporárias.
- Recuperar cópias utilizando outra cópia íntegra.
- Preservar o envelope criptográfico original.
- Monitorar o estado de preservação das memórias.
- Registrar incidentes e falhas operacionais.
- Permitir acompanhamento administrativo.
- Controlar o consumo de recursos das verificações.

Não executar novas operações AES-GCM durante
a recuperação de cópias existentes.

Não consumir novos nonces.

Não acessar o conteúdo descriptografado das memórias.

Executar exclusivamente com material sintético
em DEV e TEST.

## 3. Documentação de referência

Consultar AGENTS.md, as skills aplicáveis e:

- PROJECT_SPECIFICATION.md
- BUSINESS_RULES.md
- ARCHITECTURE.md
- SECURITY.md
- CRYPTOGRAPHIC_CONTRACT.md
- ENCRYPTION_FORMAT.md
- CAPSULE_API_INTEGRATION.md
- NONCE_MANAGEMENT.md
- KEY_RECOVERY.md
- PENDING_DECISIONS.md
- TECHNICAL_REVIEW_BACKLOG.md
- ADR-015

Consultar a implementação efetiva do RF023:

- encrypted_objects.
- encrypted_object_replicas.
- encrypted_object_transfers.
- EncryptedStorage::Preservation.
- EncryptedObjectReplicationJob.
- Mecanismos de transferência e reconciliação.
- Perfil worker-storage.
- Guia ENCRYPTED_STORAGE_DEV.md.

Reutilizar as abstrações existentes.

Não criar um segundo catálogo de envelopes
ou uma implementação paralela de replicação.

## 4. Princípios de preservação

O SHA-256 confiável registrado pelo RF023 constitui
a referência de integridade do envelope.

Preservar permanentemente:

- Identidade do envelope.
- Identidade da revisão original.
- Identidade da tentativa criptográfica.
- UUID da cápsula.
- UUID do depósito.
- UUID do objeto.
- Finalidade.
- Tamanho esperado.
- Versões criptográficas.
- SHA-256 esperado.

Nenhuma verificação ou recuperação poderá
alterar esses dados para acomodar divergências.

O processo de recuperação deverá copiar exatamente
os bytes do envelope original.

Não utilizar o maior número de cópias coincidentes
como substituto do digest confiável.

Mesmo quando duas cópias forem idênticas entre si,
ambas deverão ser comparadas com a referência original.

O SHA-256 detecta divergências em relação à
referência confiável.

Não representa, isoladamente, proteção contra
comprometimento simultâneo do catálogo e dos storages.

## 5. Escopo dos objetos monitorados

Monitorar os envelopes que já foram confirmados
como preservados pelo RF023.

Incluir envelopes anteriormente confirmados que
tenham perdido uma ou ambas as cópias verificadas.

Não utilizar este requisito para:

- Recuperar uploads temporários do usuário.
- Processar vídeos não aprovados.
- Recuperar tentativas iniciais ainda incompletas.
- Publicar envelopes obsoletos.
- Reativar conteúdo substituído.

As tentativas iniciais continuam sob responsabilidade
do fluxo de preservação e reconciliação do RF023.

Distinguir o monitoramento de um envelope preservado
da seleção comercial de uma memória.

Não depender da existência do plaintext original
para verificar ou recuperar envelopes preservados.

A expiração do arquivo temporário original não
invalida a integridade de um envelope histórico.

## 6. Modalidades de verificação

Implementar duas modalidades.

### 6.1. Verificação de existência

Utilizar HEAD ou operação equivalente do adaptador.

Verificar:

- Existência do objeto.
- Possibilidade de acesso.
- Tamanho informado.
- Metadados técnicos disponíveis.

A verificação de existência será uma operação
de menor custo.

Não atualizar a data da última verificação integral
apenas porque HEAD foi bem-sucedido.

Não considerar uma cópia íntegra exclusivamente
com base em sua existência ou tamanho.

### 6.2. Verificação integral

Realizar leitura completa e incremental do envelope.

Calcular:

- Quantidade efetiva de bytes recebidos.
- SHA-256 do envelope completo.

Comparar os resultados com os metadados confiáveis
registrados no RF023.

Não utilizar como substituto:

- ETag.
- Data de modificação.
- Metadado SHA-256 informado durante o upload.
- HEAD bem-sucedido.
- Tamanho isolado.

Não exigir autenticação AES-GCM a cada verificação
periódica de uma cópia vinculada ao digest confiável.

A verificação deverá funcionar sem acesso
às Capsule Keys.

## 7. Estados de integridade

Manter os estados de transferência existentes
do RF023.

Adicionar uma dimensão de saúde das cópias,
sem misturar transferência, disponibilidade
e integridade em um único estado ambíguo.

Estados sugeridos:

- healthy.
- missing.
- corrupted.
- unavailable.
- verification_pending.

Adequar a nomenclatura ao modelo existente.

Healthy:

Última verificação integral concluída com tamanho
e SHA-256 correspondentes à referência.

Missing:

Ausência do objeto confirmada por resposta
conclusiva do storage e reconciliação aplicável.

Corrupted:

Tamanho ou SHA-256 observado diverge da referência
durante uma leitura conclusiva.

Unavailable:

Não foi possível determinar a integridade devido
a indisponibilidade, timeout, falha de autorização
ou erro operacional.

Verification pending:

A cópia necessita de verificação integral ou
ainda não possui resultado aplicável.

Não transformar timeout, HTTP 403 ou HTTP 503
em confirmação de perda.

Uma leitura interrompida por erro de transporte
não comprova corrupção do objeto remoto.

Preservar o último resultado conclusivo conhecido,
mesmo quando uma nova tentativa for inconclusiva.

## 8. Saúde da preservação

Representar a situação operacional do envelope
separadamente do estado comercial do depósito.

Estados conceituais:

- healthy.
- degraded.
- unknown.
- recovery_required.
- critical.

Healthy:

Duas cópias selecionadas com verificações integrais
válidas segundo a política de acompanhamento,
sem incidente posterior não resolvido.

Degraded:

Existe pelo menos uma cópia íntegra conhecida
e a redundância está comprometida.

Unknown:

A disponibilidade atual não pode ser determinada
com evidência suficiente.

Recovery required:

Existe necessidade identificada de recompor
uma cópia, aguardando execução ou nova tentativa.

Critical:

Não foi possível confirmar nenhuma cópia íntegra
e existe evidência conclusiva de perda ou corrupção
de uma ou mais cópias.

Duas cópias temporariamente indisponíveis deverão
gerar alerta operacional de alta prioridade,
sem declarar perda definitiva.

Uma última verificação bem-sucedida não comprova
disponibilidade permanente.

Não representar ausência de evidência como
evidência de preservação.

Documentar a precedência e as transições
dos estados escolhidos.

Não alterar indevidamente o histórico de
redundant_verified registrado pelo RF023.

## 9. Persistência das verificações

Reutilizar o catálogo de réplicas existente.

Adicionar somente os campos e estruturas necessários.

Metadados sugeridos por réplica:

- health_state.
- last_existence_check_at.
- last_integrity_check_at.
- last_successful_integrity_check_at.
- next_existence_check_at.
- next_integrity_check_at.
- last_observed_size.
- last_observed_sha256.
- consecutive_failures.
- last_error_code.

Preservar separadamente:

- Tamanho esperado.
- Tamanho observado.
- Digest esperado.
- Digest observado.

A verificação deverá estar vinculada ao identificador
da localização ou candidato efetivamente examinado.

Não aplicar o resultado de uma localização antiga
a uma cópia selecionada posteriormente.

Utilizar timestamps UTC.

Adicionar índices adequados às consultas de
verificações vencidas e recuperação pendente.

Não armazenar uma linha por bloco de bytes verificado.

Evitar histórico ilimitado de verificações bem-sucedidas.

A política de retenção detalhada dos registros
operacionais permanecerá vinculada à PD-13.

## 10. Política de frequência

Implementar frequência configurável para:

- Verificação de existência.
- Verificação integral.
- Nova tentativa após falha transitória.
- Reavaliação de incidentes.
- Execução do agendador.

Valores de referência para DEV:

- Agendador: 60 segundos.
- Verificação de existência: 24 horas.
- Verificação integral: 30 dias.
- Lote de seleção: 25 registros.
- Concorrência inicial: 1 worker de integridade.

Permitir intervalos reduzidos em testes controlados.

Não utilizar automaticamente esses valores
como política definitiva de produção.

Validar que os intervalos são positivos,
coerentes e explicitamente configurados.

Não permitir configurações que provoquem
execução contínua sem intervalo.

A frequência definitiva dependerá de:

- Volume armazenado.
- Tipo de storage.
- Custos de leitura.
- Custos de transferência.
- Tempo de recuperação.
- Risco operacional.
- Recursos de checksum do fornecedor.

Manter PD-01 e PD-13 abertas.

## 11. Agendamento progressivo

Utilizar Solid Queue e os mecanismos recorrentes
existentes no projeto.

Criar um agendador que selecione verificações vencidas.

Priorizar:

1. Incidentes críticos pendentes de reavaliação.
2. Cópias degradadas.
3. Recuperações autorizadas pendentes.
4. Verificações integrais vencidas.
5. Verificações de existência vencidas.

Reservar capacidade para as verificações periódicas
normais, evitando que incidentes recorrentes
impeçam indefinidamente o restante do acervo
de ser examinado.

Utilizar consultas indexadas e lotes limitados.

Não carregar o catálogo completo em memória.

Não criar um job para cada memória do acervo
simultaneamente.

Distribuir as datas de verificação para evitar
concentração desnecessária de tarefas.

Uma indisponibilidade geral de storage não deverá
provocar tempestade de jobs para milhões de objetos.

Aplicar contenção por storage e intervalos de
retomada após falhas generalizadas.

## 12. Jobs de verificação

Implementar jobs equivalentes a:

- EncryptedObjectExistenceCheckJob.
- EncryptedObjectIntegrityCheckJob.
- EncryptedObjectRepairJob.

Adequar os nomes e a quantidade de classes
à estrutura existente.

Os argumentos deverão conter somente referências
persistentes, preferencialmente UUIDs.

Não incluir:

- Envelope completo.
- Plaintext.
- Capsule Key.
- KEK.
- Credenciais.
- Arquivos temporários.
- Dados pessoais.

Utilizar filas dedicadas quando necessário
para separar verificações periódicas de
replicações e recuperações prioritárias.

Evitar que verificações extensivas atrasem
a preservação de novos envelopes.

Não introduzir outro sistema de filas.

## 13. Fluxo de verificação integral

O serviço deverá:

1. Localizar a réplica selecionada.
2. Conferir os metadados imutáveis.
3. Registrar ou reservar a execução.
4. Obter a localização correspondente.
5. Realizar leitura incremental.
6. Calcular tamanho e SHA-256.
7. Comparar com a referência confiável.
8. Obter o lock necessário para confirmação.
9. Conferir se a localização continua selecionada.
10. Persistir o resultado observado.
11. Atualizar a saúde do envelope.
12. Programar a próxima verificação.
13. Solicitar recuperação quando aplicável.

Não manter transações PostgreSQL abertas
durante operações S3.

Não gravar arquivos temporários somente para
calcular SHA-256 quando a leitura incremental
for suficiente.

Uma execução antiga não poderá confirmar
o resultado de uma localização substituída.

## 14. Identificação de incidentes

Criar uma estrutura simples para registrar
incidentes ativos de integridade.

Reutilizar mecanismos existentes quando adequados.

Categorias mínimas:

- Cópia ausente.
- Cópia corrompida.
- Storage indisponível.
- Falha de autorização.
- Redundância comprometida.
- Nenhuma cópia íntegra confirmada.
- Falha de recuperação.
- Verificação excessivamente atrasada.

Registrar:

- Identificador do incidente.
- Envelope ou storage afetado.
- Categoria.
- Gravidade.
- Estado.
- Data da primeira ocorrência.
- Data da última ocorrência.
- Quantidade de ocorrências.
- Código de erro sanitizado.
- Data de resolução, quando aplicável.

Estados mínimos:

- open.
- resolved.

Evitar criar um novo incidente idêntico
para cada nova tentativa.

Agrupar indisponibilidades generalizadas
por storage quando possível.

Não ocultar incidentes individuais de corrupção
confirmada em razão de agrupamento operacional.

A resolução deverá depender de evidência real
de recuperação ou verificação bem-sucedida.

Uma simples ação administrativa não deverá
marcar uma memória como íntegra.

## 15. Recuperação de redundância

Permitir recuperação automática quando:

- Existe envelope previamente preservado.
- Existe uma fonte íntegra verificável.
- Uma das cópias precisa ser recomposta.
- O envelope continua elegível à preservação.
- A operação respeita o estado persistente.

A recuperação deverá:

1. Selecionar uma fonte candidata.
2. Ler integralmente o envelope da fonte.
3. Confirmar tamanho e SHA-256 esperados.
4. Utilizar os mesmos bytes verificados.
5. Criar uma nova localização de destino.
6. Gravar o envelope no storage afetado.
7. Verificar integralmente a nova cópia.
8. Confirmar a seleção em transação.
9. Recalcular a saúde da preservação.
10. Resolver o incidente correspondente.

Permitir recuperação nos dois sentidos:

- Primário para secundário.
- Secundário para primário.

Não pressupor que o primário sempre será
a fonte saudável.

Não utilizar uma cópia cuja integridade tenha
sido refutada.

O resultado antigo de uma verificação não será
suficiente para autorizar a cópia corretiva.

A fonte utilizada deverá ser verificada novamente
durante o fluxo de recuperação.

## 16. Preservação da identidade criptográfica

A recuperação deverá manter:

- Mesmo encrypted_object.
- Mesmo attempt_uuid criptográfico.
- Mesmo object_uuid.
- Mesmo nonce incorporado ao envelope.
- Mesmo ciphertext.
- Mesma tag.
- Mesmo tamanho.
- Mesmo SHA-256.

Criar somente uma nova transferência
ou localização física.

Reutilizar encrypted_object_transfers
do RF023 quando aplicável.

Não executar AES-GCM novamente.

Não solicitar uma reserva ao RF021.

Não recuperar a Capsule Key.

Não criar uma nova tentativa criptográfica
para reparar uma cópia existente.

A recuperação é uma operação de preservação
de bytes, não uma operação de criptografia.

## 17. Recuperação sem sobrescrita

Utilizar a estratégia de localizações
exclusivas do RF023.

A cópia corretiva deverá ser gravada em uma
nova localização identificada por UUID.

Utilizar PUT condicional quando suportado.

Não sobrescrever automaticamente a localização
original corrompida.

Não excluir a localização anterior.

Preservar o histórico do candidato substituído
e seu resultado de verificação.

A seleção da nova localização somente poderá
ocorrer após sua verificação integral.

Manter a localização antiga identificável
para reconciliação, auditoria e futura limpeza.

Não considerar a exclusão automática
de cópias antigas como parte deste requisito.

## 18. Confirmação transacional da recuperação

Após a verificação da nova cópia:

- Obter locks na ordem definida pelo projeto.
- Conferir a identidade imutável do envelope.
- Conferir a localização anteriormente selecionada.
- Conferir o token da execução.
- Conferir a elegibilidade atual da preservação.
- Conferir o tamanho e o SHA-256 observados.
- Confirmar a nova localização.
- Atualizar a saúde da réplica.
- Atualizar a saúde do envelope.
- Registrar o resultado do incidente.

Realizar a confirmação em uma única transação.

Não manter operações de storage dentro
da transação final.

Não exigir que o vídeo temporário original
continue disponível.

Não exigir nova aprovação do titular para
recuperar os mesmos bytes de uma memória
já preservada e elegível.

Não reativar envelopes obsoletos ou
substituídos indevidamente.

A recuperação física não deverá alterar
a seleção comercial da revisão.

## 19. Ausência de fonte íntegra

Caso nenhuma cópia íntegra possa ser confirmada:

- Não realizar recuperação automática.
- Não replicar bytes corrompidos.
- Não alterar o SHA-256 esperado.
- Não executar nova criptografia.
- Não excluir objetos existentes.
- Registrar incidente de alta prioridade.
- Preservar todas as evidências disponíveis.

Distinguir:

- Indisponibilidade temporária.
- Ausência confirmada.
- Corrupção confirmada.
- Resultado inconclusivo.
- Impossibilidade atual de recuperação.

Não declarar perda definitiva apenas
porque as duas leituras falharam.

Uma recuperação manual futura poderá utilizar
outra cópia ou backup cuja integridade
corresponda à referência confiável.

Não implementar o Disaster Recovery Kit
completo neste requisito.

## 20. Concorrência e fencing de transferências

Reutilizar os mecanismos do RF023:

- Token de execução.
- Lease persistente.
- Localização exclusiva.
- Confirmação condicionada à execução atual.
- Reconciliação de candidatos incertos.

Impedir que dois workers:

- Selecionem resultados incompatíveis.
- Confirmem a mesma recuperação simultaneamente.
- Substituam uma cópia mais recente.
- Revertam o estado de integridade.

A expiração de uma lease não comprova que
o processo antigo foi encerrado.

Executores antigos poderão produzir candidatos,
mas não confirmar resultados obsoletos.

A transferência deverá ser limitada por timeout
compatível com a política de execução.

Não utilizar mutex local como mecanismo
de proteção entre processos.

## 21. Novas tentativas e falhas

Reutilizar a política do RF023 para falhas
transitórias e reconciliação.

Adotar inicialmente:

- Até três execuções automáticas por ciclo.
- Intervalos crescentes.
- Recuperação posterior programada.
- Limitação de concorrência.
- Contenção de falhas generalizadas por storage.

Não considerar três tentativas como autorização
para abandonar permanentemente uma memória.

Após esgotamento do ciclo:

- Manter o incidente ativo.
- Registrar a próxima reavaliação aplicável.
- Preservar as cópias existentes.

Não repetir imediatamente operações
com falha permanente de autorização.

Não realizar novas transferências corretivas
quando nenhuma fonte íntegra estiver disponível.

Não criar retries infinitos de alta frequência.

## 22. Segregação de processos

Reutilizar o perfil worker-storage quando
for suficiente para implementar o menor privilégio.

Caso necessário, criar um perfil específico
para integridade e recuperação utilizando
o mesmo monolito Rails.

O processo deverá possuir:

- Leitura dos metadados necessários.
- Leitura das cópias criptografadas.
- Gravação restrita de candidatos corretivos.
- Acesso à fila correspondente.
- Atualização controlada da saúde das réplicas.
- Registro dos incidentes.

Como a recuperação deverá funcionar em ambos
os sentidos, revisar cuidadosamente a necessidade
de escrita nos dois storages.

Não ampliar indiscriminadamente as credenciais
do worker de replicação original.

Preferir credenciais específicas para o
processo autorizado de recuperação.

Não conceder:

- Exclusão individual ou em lote.
- Acesso à custódia das Capsule Keys.
- Acesso à KEK.
- Acesso à MASTER.
- Acesso ao segredo de identidade.
- Credenciais de reserva de nonces.
- Acesso aos vídeos em plaintext.
- Acesso aos namespaces temporários não necessários.

Não conceder acesso aos envelopes
à API pública.

## 23. Segregação PostgreSQL

Conceder somente os privilégios necessários
às operações de verificação e recuperação.

Preservar a imutabilidade de:

- Identidade do envelope.
- Identidade criptográfica.
- SHA-256 esperado.
- Tamanho esperado.
- Versões criptográficas.
- Associação histórica.

Impedir alteração arbitrária dos estados
de verificação por papéis não autorizados.

A administração deverá consultar projeções
operacionais restritas.

Não conceder acesso administrativo genérico
a todo o catálogo criptográfico.

Não permitir que uma confirmação de recuperação
seja realizada sem os vínculos previstos
pelas constraints e serviços autorizados.

Validar os grants utilizando conexões
PostgreSQL reais.

## 24. Monitoramento administrativo

Implementar consulta administrativa privada
de saúde da preservação.

Rotas sugeridas:

GET /api/v1/admin/storage/health

GET /api/v1/admin/storage/incidents

GET /api/v1/admin/storage/incidents/:id

Adequar as rotas ao padrão existente.

Criar permissão específica:

storage.integrity.read

Exigir:

- Sessão administrativa válida.
- MFA concluído.
- Permissão explícita.

Não exigir nova confirmação de senha e TOTP
para consultas somente leitura.

Não implementar ações HTTP de exclusão,
alteração manual de digest ou declaração
manual de integridade.

Não implementar interface gráfica neste RF.

## 25. Indicadores administrativos

Disponibilizar informações como:

- Disponibilidade conhecida dos storages.
- Incidentes ativos.
- Incidentes críticos.
- Recuperações pendentes.
- Recuperações em execução.
- Recuperações concluídas.
- Verificações atrasadas.
- Última execução do agendador.
- Data da atualização dos indicadores.

Distinguir quantidade total de objetos
da quantidade verificada recentemente.

Não apresentar informações desatualizadas
como estado atual confirmado.

Utilizar consultas indexadas e paginação.

Evitar agregações integrais sobre milhões
de registros a cada requisição.

Caso sejam necessárias métricas agregadas,
utilizar mecanismo simples de atualização
periódica e indicar o instante da coleta.

Uma falha na atualização das métricas
não deverá ser representada por todos
os indicadores iguais a zero.

## 26. Alertas administrativos

Registrar alertas para:

- Redundância comprometida.
- Corrupção confirmada.
- Storage indisponível.
- Ausência de fonte íntegra.
- Falha persistente de recuperação.
- Atraso excessivo nas verificações.
- Falha operacional do agendador.

A administração deverá conseguir identificar
os incidentes pelas consultas privadas.

Não implementar neste RF:

- Envio de e-mail real.
- Envio de WhatsApp.
- Integrações externas de monitoramento.
- Serviços de notificações push.

Preservar a futura integração com os
mecanismos de comunicação e incidentes.

Não comunicar ao titular que sua memória
está preservada sem evidências reais
compatíveis com a RN-017.

A comunicação semestral será implementada
em requisito próprio.

## 27. Limites de recursos

Utilizar processamento incremental.

Manter buffers limitados e configurados
internamente.

A verificação por SHA-256 deverá funcionar
sem carregar vídeos completos em memória.

A recuperação poderá utilizar snapshot
privado de ciphertext para garantir
identidade entre verificação e transferência.

Não utilizar arquivos temporários de plaintext.

Implementar limites para:

- Quantidade de jobs concorrentes.
- Tamanho máximo por operação.
- Timeouts.
- Lotes do agendador.
- Espaço temporário.
- Retries.
- Volume programado de verificações.

Utilizar uma política inicial simples
de limitação de trabalho por ciclo.

Não implementar um sistema complexo
de rate limiting distribuído sem necessidade.

Não estabelecer uma taxa definitiva
de leitura para produção.

Registrar as medições observadas e
preservar a homologação futura.

## 28. Proteção contra exclusão

Preservar as regras de negócio relacionadas
à exclusão de conteúdo selado.

O RF024 não deverá excluir:

- Cópias saudáveis.
- Cópias corrompidas.
- Candidatos de transferência incerta.
- Envelopes históricos.
- Registros necessários à recuperação.

Não adicionar credenciais de exclusão
aos processos de integridade.

A futura exclusão definitiva deverá
considerar todas as localizações e versões,
inclusive candidatos históricos de recuperação.

Registrar a necessidade de coordenação
entre recuperação e exclusão definitiva.

A recuperação não poderá recriar uma memória
cuja exclusão definitiva tenha sido autorizada
e esteja sendo executada.

Como o fluxo comercial de exclusão ainda não
existe, documentar essa condição obrigatória
para integração posterior.

## 29. Disponibilidade comercial

Preservar:

- Catálogo público: commercial_available: false.
- Administração: commercially_available: false.

Não implementar:

- Pagamentos.
- Selagem.
- Abertura de cápsulas.
- Download de memórias.
- Descriptografia operacional.

Não alterar o estado comercial dos depósitos
como consequência de verificações ou recuperações.

Uma recuperação sintética não deverá
alterar a data de abertura da cápsula
ou a aprovação original do depósito.

Preservar os bloqueios criptográficos
e operacionais existentes.

## 30. Testes obrigatórios

Seguir AGENTS.md.

Executar testes proporcionais ao requisito,
com material exclusivamente sintético.

### 30.1. Verificação de existência

Validar:

- Objeto existente.
- Objeto ausente com resposta conclusiva.
- Timeout.
- Storage indisponível.
- Falha de autorização.
- Tamanho informado divergente.

Confirmar que HEAD não atualiza a data
da última verificação integral.

### 30.2. Verificação integral

Validar:

- Envelope íntegro.
- Ciphertext adulterado.
- Nonce adulterado.
- Tag adulterada.
- Cabeçalho adulterado.
- Objeto truncado.
- Objeto com bytes adicionais.
- Digest divergente.
- Tamanho divergente.
- Interrupção durante leitura.

Confirmar que o SHA-256 esperado permanece
inalterado em todos os cenários.

### 30.3. Recuperação primária para secundária

Utilizar os storages reais.

Executar:

1. Preservar envelope válido pelo RF023.
2. Induzir corrupção ou ausência no secundário.
3. Detectar o problema.
4. Confirmar a fonte primária.
5. Recuperar em nova localização.
6. Verificar a cópia recuperada.
7. Confirmar redundância restabelecida.

### 30.4. Recuperação secundária para primária

Executar o fluxo inverso.

Confirmar que o sistema não depende
da disponibilidade do primário para
utilizar uma fonte secundária íntegra.

### 30.5. Ausência de fonte válida

Validar:

- Duas cópias corrompidas.
- Duas cópias ausentes.
- Uma ausente e outra corrompida.
- Duas temporariamente indisponíveis.
- Uma corrompida e outra indisponível.

Confirmar:

- Ausência de recuperação indevida.
- Preservação do digest confiável.
- Ausência de nova criptografia.
- Incidente correspondente.
- Ausência de declaração indevida de
  perda definitiva.

### 30.6. Concorrência

Validar com PostgreSQL real:

- Dois workers verificando a mesma réplica.
- Dois workers tentando recuperar o mesmo envelope.
- Expiração de lease.
- Confirmação por execução obsoleta.
- Alteração da localização durante verificação.
- Recuperação com resultado de escrita incerto.

Preservar os resultados e candidatos
necessários à reconciliação.

### 30.7. Agendamento e capacidade

Validar:

- Seleção somente de registros vencidos.
- Limite por lote.
- Distribuição das verificações.
- Prioridade de recuperação.
- Ausência de inanição das verificações normais.
- Recuperação após interrupção do agendador.
- Ausência de enfileiramento ilimitado.
- Contenção durante indisponibilidade de storage.

Não criar milhões de registros reais
somente para validar os filtros.

### 30.8. Permissões

Validar utilizando credenciais reais:

- Leitura das cópias autorizadas.
- Gravação de candidato corretivo.
- Negação de exclusão.
- Negação de acesso à custódia.
- Negação de acesso à autoridade de nonces.
- Negação de acesso aos vídeos em plaintext.
- Proteção do digest esperado.
- Ausência de acesso público.

### 30.9. Administração

Validar:

- Sessão administrativa válida.
- MFA.
- Permissão explícita.
- Acesso negado sem autorização.
- Paginação.
- Filtros de incidentes.
- Indicadores de saúde.
- Indicadores desatualizados.
- Incidente ativo.
- Incidente resolvido por recuperação real.
- Ausência de material criptográfico secreto.

### 30.10. Jornada integrada

Executar em DEV:

1. Criar cápsula sintética.
2. Preparar vídeo aprovado.
3. Criptografar pelo RF022.
4. Preservar pelo RF023.
5. Confirmar duas cópias íntegras.
6. Registrar os totais da autoridade RF021.
7. Corromper ou remover uma cópia utilizando
   credencial exclusiva de preparação do ensaio.
8. Executar a verificação de integridade.
9. Confirmar o incidente correspondente.
10. Recuperar utilizando a cópia saudável.
11. Verificar a nova localização.
12. Comparar ambas as cópias.
13. Autenticar independentemente os envelopes.
14. Confirmar redundância restabelecida.
15. Confirmar resolução do incidente.
16. Conferir novamente os totais RF021.
17. Confirmar que nenhum nonce adicional
    foi consumido.
18. Confirmar que nenhuma nova cifra ocorreu.
19. Confirmar indisponibilidade comercial.

Executar recuperação nos dois sentidos
utilizando fixtures pequenas.

Executar pelo menos uma verificação integral
e recuperação com envelope representativo
de aproximadamente 40 MB.

Não repetir a preparação completa de mídia
quando fixtures válidas existentes forem suficientes.

### 30.11. Independência do plaintext

Demonstrar em ambiente descartável que
a verificação e a recuperação de um envelope
preservado funcionam mesmo quando o arquivo
temporário original não está disponível.

Não utilizar esse ensaio como autorização
para exclusão de conteúdos comerciais.

### 30.12. Qualidade

Ao concluir:

- Executar os testes direcionados.
- Executar a regressão padrão do RSpec.
- Executar RuboCop.
- Executar Brakeman.
- Validar OpenAPI administrativo.
- Confirmar preservação do OpenAPI público.
- Validar Docker Compose.
- Executar testes especializados de storage
  diretamente relacionados à alteração.

Não repetir o ensaio de 10.000 nonces do RF021
sem alterações na autoridade.

Não reconstruir ferramentas de vídeo
desnecessariamente.

Reutilizar as imagens e dependências existentes.

## 31. Pendências técnicas

Preservar as pendências existentes,
especialmente RT041 a RT051.

Atualizar a RT048 com os resultados
efetivos de verificação e recuperação.

Manter pendentes:

- Imutabilidade física de produção.
- Limpeza automática segura de candidatos.
- Reconciliação em escala comercial.
- Recuperação após perda física de storage.
- Coordenação com exclusão definitiva.

Complementar as pendências de capacidade com:

- Volume de leitura periódica.
- Throughput de verificação.
- Tempo de recuperação.
- Concorrência entre verificações e replicações.
- Consumo de memória.
- Consumo de CPU.
- Espaço temporário.
- Custos de requisições S3.
- Custos de transferência.
- Impacto de storages frios.

Vincular à PD-13:

- Frequência definitiva de verificação.
- Critérios de priorização.
- Política de alertas.
- Gestão de incidentes.
- Recuperação antecipada de objetos frios.

Registrar novas pendências somente quando
não houver identificador existente compatível.

Não declarar PD-01, PD-08, PD-09, PD-13
ou PD-21 integralmente resolvidas.

## 32. Fora do escopo

Não implementar:

- Alterações no Capsule Key Manager.
- Alterações no formato criptográfico.
- Alterações no HKDF.
- Nova autoridade de nonces.
- Nova criptografia durante recuperação.
- Descriptografia operacional.
- Terceira cópia obrigatória.
- Novo fornecedor de storage.
- Migração para storage frio.
- Política definitiva de Object Lock.
- Exclusão automática de cópias.
- Recuperação integral de desastre.
- Recuperação física de infraestrutura.
- Pagamentos.
- Selagem comercial.
- Abertura de cápsulas.
- Download de memórias.
- Interface gráfica administrativa.
- Envio real de notificações.
- Auditoria abrangente da aplicação.
- DR Kit completo.

## 33. Documentação

Atualizar somente os documentos afetados:

- README.
- CHANGELOG.
- ARCHITECTURE.md.
- SECURITY.md.
- Documentação de storage.
- Documentação PostgreSQL.
- Documentação de privilégios.
- CAPSULE_API_INTEGRATION.md.
- OpenAPI administrativo.
- TECHNICAL_REVIEW_BACKLOG.md.
- PENDING_DECISIONS.md, quando aplicável.

Criar um guia operacional de integridade
e recuperação de envelopes.

Criar ADR específica para registrar
a política de verificação progressiva
e recuperação corretiva.

Documentar:

- Modalidades de verificação.
- Estados de saúde.
- Política de frequência DEV.
- Agendamento.
- Controle de capacidade.
- Gestão de incidentes.
- Recuperação nos dois sentidos.
- Preservação do digest original.
- Ausência de novas cifras.
- Ausência de consumo de nonces.
- Segregação de permissões.
- Limitações de produção.

Não declarar funcionalidades futuras
como implementadas.

## 34. Critérios de aceitação

O RF024 será considerado concluído em DEV quando:

- O agendamento progressivo estiver funcional.
- As verificações de existência estiverem funcionais.
- As verificações integrais estiverem funcionais.
- A corrupção puder ser identificada.
- Objetos ausentes puderem ser identificados.
- Indisponibilidade não for confundida com perda.
- Os incidentes forem registrados.
- A recuperação primária para secundária funcionar.
- A recuperação secundária para primária funcionar.
- O envelope original permanecer inalterado.
- O SHA-256 esperado permanecer inalterado.
- Nenhuma nova criptografia ocorrer na recuperação.
- Nenhum novo nonce for consumido.
- Cópias divergentes não forem selecionadas.
- A recuperação utilizar nova localização.
- A concorrência estiver controlada.
- Os jobs respeitarem os limites operacionais.
- A administração puder consultar a saúde.
- Nenhuma cópia for excluída automaticamente.
- Nenhum depósito for selado.
- A comercialização permanecer desabilitada.
- As jornadas integradas estiverem aprovadas.
- Os testes aplicáveis estiverem aprovados.
- A documentação estiver atualizada.

A conclusão em DEV não representa garantia
de preservação física de longo prazo.

A homologação de produção dependerá dos
fornecedores, da infraestrutura, dos
testes de restauração e da política
operacional definitiva.

## 35. Relatório final

Apresentar:

- Resumo da implementação.
- Arquivos criados e modificados.
- Migrations e estrutura do banco.
- Estados de integridade.
- Estados de preservação.
- Política de frequência DEV.
- Agendador e jobs implementados.
- Política de concorrência.
- Estratégia de recuperação.
- Gestão de incidentes.
- Endpoints administrativos.
- Permissões PostgreSQL e S3.
- Evidências de recuperação nos dois sentidos.
- Evidências de ausência de novas cifras.
- Evidências de ausência de consumo de nonces.
- Evidências de preservação do SHA-256.
- Evidências dos testes de concorrência.
- Evidências de recuperação sem plaintext.
- Medições observadas.
- Resultado dos testes.
- Resultado do RuboCop e Brakeman.
- Pendências atualizadas.
- Limitações identificadas.
- Documentação atualizada.
- Versão final da aplicação.
- Versões dos contratos OpenAPI.

Distinguir funcionalidades implementadas,
testes efetivamente executados e
homologações futuras.

Não implementar requisitos posteriores.