# RF023 — Armazenamento Criptografado Redundante

## 1. Identificação

- Projeto: Capsule API.
- Requisito: RF023.
- Versão da aplicação: 0.23.0.
- Dependências: RF003, RF018, RF019, RF020, RF021 e RF022.
- Ambientes de implementação: DEV e TEST.

## 2. Objetivo

Implementar a persistência durável e redundante dos
envelopes criptográficos produzidos pelo RF022.

Cada envelope deverá ser armazenado em dois storages
independentes, com verificação de integridade individual.

A implementação deverá:

- Preservar exatamente os bytes produzidos pelo RF022.
- Evitar novas criptografias durante a replicação.
- Permitir recuperação de transferências interrompidas.
- Controlar individualmente o estado de cada cópia.
- Registrar metadados confiáveis no PostgreSQL.
- Impedir publicação de revisões obsoletas.
- Suportar múltiplos workers concorrentes.
- Preservar o conteúdo aprovado original.
- Manter a comercialização desabilitada.

Executar exclusivamente com material sintético
em DEV e TEST.

Não implementar a selagem comercial dos depósitos.

## 3. Documentação de referência

Consultar AGENTS.md, as skills aplicáveis e:

- PROJECT_SPECIFICATION.md
- BUSINESS_RULES.md
- ARCHITECTURE.md
- SECURITY.md
- CRYPTOGRAPHIC_CONTRACT.md
- ENCRYPTION_FORMAT.md
- CAPSULE_API_INTEGRATION.md
- CAPSULE_KEY_CUSTODY.md
- NONCE_MANAGEMENT.md
- KEY_RECOVERY.md
- PENDING_DECISIONS.md
- TECHNICAL_REVIEW_BACKLOG.md
- ADR-013
- ADR-014

Consultar a implementação efetiva:

- Adaptadores de storage do RF003.
- Aprovação de vídeos do RF018.
- Custódia do RF020.
- Autoridade de nonces do RF021.
- EnvelopeEncryption do RF022.
- EnvelopeVerification do RF022.
- Perfil worker-crypto.

Reutilizar os serviços e abstrações existentes.

Não criar uma segunda implementação de storage
ou criptografia paralela às existentes.

## 4. Arquitetura de armazenamento

Utilizar os dois storages SeaweedFS existentes:

- storage-primary.
- storage-secondary.

Manter acesso por API compatível com S3.

Cada storage deverá preservar:

- Endpoint independente.
- Credenciais independentes.
- Volume persistente independente.
- Configuração independente.
- Controle individual de disponibilidade.

O PostgreSQL armazenará exclusivamente os metadados
necessários ao controle dos envelopes e suas cópias.

Não armazenar vídeos ou mensagens criptografadas
diretamente em colunas do PostgreSQL.

Não adicionar:

- Redis.
- Sidekiq.
- Kafka.
- Microsserviços independentes.
- Novo fornecedor de Object Storage.
- Novo sistema de filas.

Reutilizar Solid Queue para a replicação assíncrona.

Os dois storages existentes no mesmo host representam
redundância lógica para DEV e TEST.

Não declarar redundância física de produção homologada.

A quantidade definitiva de cópias e os fornecedores
de produção permanecem vinculados à PD-01.

## 5. Princípio de criptografia única

O RF022 será responsável pela produção do envelope
criptográfico.

O RF023 será responsável pela sua preservação.

Uma tentativa criptográfica bem-sucedida deverá produzir
um único envelope contendo:

- Cabeçalho v1.
- Nonce.
- Ciphertext.
- Tag de autenticação.

As cópias armazenadas deverão ser binariamente idênticas.

Não executar AES-GCM separadamente para cada storage.

Não reservar nonces adicionais para:

- Replicação.
- Reenvio dos mesmos bytes.
- Verificação SHA-256.
- Consulta de metadados.
- Recuperação de uma cópia existente.

Uma nova operação AES-GCM somente será necessária
quando não existir envelope íntegro e recuperável
da tentativa anterior.

Nesse caso, exigir nova autorização operacional,
novo identificador de tentativa e novo nonce RF021.

Nunca reutilizar um nonce anterior.

Preservar os limites e a política do RF021.

## 6. Identificação dos envelopes

Distinguir:

1. Identidade permanente da revisão do conteúdo.
2. Identidade da tentativa criptográfica.
3. Identidade do envelope produzido.
4. Identidade de cada cópia física.

A identidade da revisão deverá preservar:

- UUID da cápsula.
- UUID do depósito.
- UUID do objeto.
- Finalidade: vídeo ou mensagem.

A tentativa criptográfica deverá possuir UUID próprio.

Uma nova criptografia da mesma revisão produzirá
um novo envelope e uma nova tentativa.

A repetição de uma transferência do mesmo envelope
não deverá criar uma nova tentativa criptográfica.

Não utilizar o nonce como identificador público.

Não utilizar nomes originais de arquivos, títulos,
e-mails ou outros dados pessoais nas chaves S3.

## 7. Organização das chaves de armazenamento

Utilizar um namespace específico para os envelopes.

Estrutura sugerida:

encrypted/v1/<capsule_uuid>/<deposit_uuid>/<object_uuid>/<attempt_uuid>.bin

Utilizar somente UUIDs canônicos e segmentos fixos
controlados pela aplicação.

O storage primário e secundário poderão utilizar
a mesma chave relativa em seus respectivos namespaces.

A localização deverá identificar a tentativa
criptográfica de maneira inequívoca.

Não sobrescrever envelopes de tentativas anteriores.

Não reutilizar uma chave S3 para conteúdo diferente.

Não aceitar caminhos de armazenamento fornecidos
arbitrariamente pelo cliente.

Manter os buckets ou prefixos privados.

Não disponibilizar URLs públicas ou presigned URLs
para os envelopes neste requisito.

## 8. Catálogo de envelopes

Criar uma estrutura persistente para controlar
os envelopes criptográficos.

Denominação sugerida:

encrypted_objects

Estrutura mínima:

- id: UUID.
- capsule_id: UUID.
- deposit_id: UUID.
- object_uuid: UUID.
- attempt_uuid: UUID.
- purpose: texto ou inteiro controlado.
- envelope_version: inteiro.
- crypto_version: inteiro.
- key_generation: inteiro.
- plaintext_size: bigint.
- envelope_size: bigint.
- envelope_sha256: bytea.
- state: texto.
- created_at: timestamp.
- updated_at: timestamp.
- redundancy_verified_at: timestamp opcional.
- invalidated_at: timestamp opcional.

Vincular explicitamente a revisão aprovada do vídeo
quando a finalidade for vídeo.

Preservar os metadados necessários para conferir
a identidade exata da revisão e sua aprovação.

A estrutura poderá ser adaptada ao modelo existente,
evitando duplicação desnecessária.

Aplicar:

- Chaves primárias UUID.
- FKs restritivas para cápsula e depósito.
- Associação consistente entre depósito e cápsula.
- Unicidade da tentativa criptográfica.
- SHA-256 com exatamente 32 bytes.
- Tamanhos não negativos.
- Versões suportadas.
- Finalidades reconhecidas.
- Estados válidos.
- Envelope size igual a plaintext size + 83.

A identidade, o digest, os tamanhos e as versões
do envelope deverão permanecer imutáveis depois
do registro inicial.

Não permitir a substituição desses campos para
acomodar divergências encontradas nos storages.

Não armazenar:

- MASTER.
- Capsule Key.
- KEK.
- Segredo de identidade.
- Plaintext.
- Ciphertext completo.

O nonce permanecerá incorporado ao envelope v1.

Não duplicá-lo em uma coluna sem necessidade
operacional demonstrada.

## 9. Catálogo das cópias

Criar uma estrutura persistente para representar
as cópias de cada envelope.

Denominação sugerida:

encrypted_object_replicas

Estrutura mínima:

- id: UUID.
- encrypted_object_id: UUID.
- storage_role: primary ou secondary.
- storage_key: texto.
- state: texto.
- transfer_attempts: inteiro.
- verified_size: bigint opcional.
- verified_sha256: bytea opcional.
- last_attempt_at: timestamp opcional.
- verified_at: timestamp opcional.
- last_error_code: texto opcional.
- created_at: timestamp.
- updated_at: timestamp.

Aplicar:

- FK restritiva para encrypted_objects.
- Unicidade de envelope e storage_role.
- Unicidade de storage_role e storage_key.
- Estados e papéis de storage reconhecidos.
- Contadores não negativos.
- Digest verificado com exatamente 32 bytes.

Não considerar uma cópia verificada quando
existir somente uma confirmação de upload.

Preservar separadamente:

- Digest esperado do envelope.
- Digest observado na cópia armazenada.

Não atualizar o digest esperado para fazê-lo
coincidir com uma cópia divergente.

## 10. Estados de preservação

Implementar uma máquina de estados simples
e consistente com o padrão existente.

Estados sugeridos para o envelope:

- pending_storage.
- replicating.
- redundant_verified.
- storage_failed.
- superseded.

Estados sugeridos para cada cópia:

- pending.
- transferring.
- unverified.
- verified.
- failed.
- inconsistent.

Adequar a nomenclatura ao projeto.

O estado redundant_verified somente poderá
ser atingido quando:

1. A cópia primária estiver verificada.
2. A cópia secundária estiver verificada.
3. Ambas corresponderem ao digest esperado.
4. Ambas possuírem o tamanho esperado.
5. A revisão do conteúdo continuar elegível.
6. A associação histórica permanecer consistente.

Uma falha em uma cópia não deverá invalidar
automaticamente a cópia íntegra existente.

O estado redundant_verified representa a confirmação
obtida na última verificação.

Não representa garantia de disponibilidade permanente.

A detecção posterior de corrupção ou desaparecimento
de cópias será tratada no RF024.

## 11. Registro antes da transferência

O RF022 disponibiliza o resultado dentro de um
bloco de consumo de artefato temporário.

Integrar esse contrato ao RF023.

Após a produção completa do envelope, registrar
duravelmente no PostgreSQL:

- Identidade da tentativa.
- Identidade do conteúdo.
- Tamanho esperado.
- SHA-256 esperado.
- Versões criptográficas.
- Localizações previstas das duas cópias.
- Estados iniciais de transferência.

Confirmar o commit desses metadados antes
de iniciar a gravação definitiva no storage.

Esse registro permitirá reconciliar uma gravação
cujo resultado se torne incerto.

Não manter transações PostgreSQL abertas durante
criptografia ou transferência de arquivos.

Caso o processo termine antes do registro inicial,
o nonce utilizado continuará consumido.

Caso termine depois do registro, a tentativa
deverá permanecer recuperável ou identificável
como incompleta.

Não declarar uma tentativa concluída com base
apenas em seu registro no PostgreSQL.

## 12. Gravação inicial no storage primário

Utilizar o perfil criptográfico autorizado
para consumir o envelope produzido pelo RF022.

O fluxo deverá:

1. Receber o envelope completo.
2. Registrar os metadados esperados.
3. Transferir os bytes ao storage primário.
4. Confirmar o resultado da transferência.
5. Verificar tamanho e SHA-256 do objeto armazenado.
6. Registrar o estado verificado da cópia primária.
7. Autorizar a replicação assíncrona.

A transferência deverá ocorrer incrementalmente.

Não carregar integralmente o envelope na memória.

Não persistir a Capsule Key ou o nonce operacional
como argumentos de transferência.

O processo criptográfico poderá receber permissão
restrita de gravação no namespace correspondente
do storage primário.

Não conceder acesso de exclusão definitiva.

O processo não precisará possuir credenciais
de gravação no storage secundário.

Após confirmar a cópia primária, o envelope
temporário local poderá ser descartado conforme
o contrato do RF022.

O armazenamento temporário local não será
considerado uma terceira cópia durável.

## 13. Proteção contra sobrescrita

Tratar a identidade de cada envelope e sua
localização como imutáveis.

Antes de gravar em uma localização existente:

- Verificar sua associação esperada.
- Conferir seu tamanho.
- Conferir integralmente seu SHA-256.

Se o conteúdo já existir e corresponder ao
envelope esperado, aproveitar a cópia existente.

Se o conteúdo existir e divergir, bloquear
a operação nessa localização.

Não sobrescrever automaticamente o objeto divergente.

Utilizar criação condicional ou mecanismo equivalente
quando suportado pelo fornecedor e pela versão
efetiva do SeaweedFS.

Validar o comportamento real do mecanismo.

Uma combinação de HEAD seguido de PUT não oferece,
isoladamente, garantia atômica contra sobrescrita.

Caso o fornecedor não ofereça proteção adequada:

- Registrar a limitação.
- Utilizar localizações exclusivas por transferência
  e seleção controlada do resultado, se necessário.
- Preservar os objetos candidatos até reconciliação.
- Impedir substituição lógica de um envelope válido.
- Manter a homologação de imutabilidade física pendente.

Não declarar Object Lock implementado sem
comprovar suporte e comportamento efetivos.

Preservar a RT relacionada à proteção física
contra exclusão e sobrescrita de conteúdo.

## 14. Replicação assíncrona

Implementar um job Solid Queue responsável
pela replicação dos envelopes.

Nome sugerido:

EncryptedObjectReplicationJob

Criar uma fila específica ou utilizar uma
fila existente compatível com a segregação.

O job deverá receber somente o UUID do envelope
ou da operação persistente correspondente.

Não incluir nos argumentos:

- Envelope completo.
- Plaintext.
- Capsule Key.
- KEK.
- Segredo de identidade.
- Credenciais S3.
- Caminhos temporários locais.

O worker deverá:

1. Localizar o envelope registrado.
2. Conferir o estado da operação.
3. Localizar a cópia primária verificada.
4. Obter o tamanho e digest esperados.
5. Ler o envelope primário incrementalmente.
6. Conferir sua integridade.
7. Transferir exatamente os mesmos bytes ao secundário.
8. Verificar integralmente a cópia secundária.
9. Registrar a conclusão da replicação.
10. Solicitar a confirmação transacional da preservação.

Não descriptografar o envelope para replicá-lo.

Não recuperar a Capsule Key.

Não solicitar novos nonces.

Não executar nova criptografia.

## 15. Fonte estável durante a replicação

A verificação da origem deverá corresponder
aos mesmos bytes enviados ao storage secundário.

Não verificar uma leitura do objeto e transferir
outra leitura sem garantir identidade.

Utilizar mecanismos existentes de leitura incremental
ou um snapshot privado de ciphertext quando necessário.

Caso a integridade somente possa ser concluída
ao final da transferência:

- Manter a cópia de destino como não verificada.
- Não confirmar sua publicação.
- Registrar divergências de forma segura.

Não carregar integralmente vídeos na memória.

Não introduzir dependência entre a localização
do worker criptográfico e o worker de replicação.

O worker de replicação deverá funcionar em outra
instância do aplicativo, utilizando somente o estado
persistente e os storages autorizados.

## 16. Verificação de integridade

Utilizar SHA-256 calculado incrementalmente
sobre o envelope completo armazenado.

Verificar:

- Cabeçalho.
- Nonce.
- Ciphertext.
- Tag de autenticação.

Todos esses bytes deverão participar do digest.

Para considerar uma cópia verificada:

- O tamanho recebido deverá corresponder ao esperado.
- O SHA-256 calculado deverá corresponder ao esperado.
- A transferência deverá ter sido concluída.
- A associação da cópia deverá permanecer consistente.

Não considerar suficiente:

- Resposta HTTP 200 do upload.
- HEAD bem-sucedido.
- Existência do objeto.
- Tamanho isolado.
- ETag isolado.
- Metadado SHA-256 enviado pelo próprio cliente.

Nesta entrega, utilizar leitura efetiva da cópia
armazenada para confirmar sua integridade.

Reutilizar os adaptadores e verificadores do RF003.

Não executar nova autenticação AES-GCM em cada
replicação quando o envelope previamente validado
estiver vinculado ao digest confiável.

O SHA-256 não substitui a autenticação AES-GCM.

O worker de replicação não precisará possuir
acesso à chave criptográfica.

## 17. Confirmação transacional da revisão

Resolver o risco identificado no relatório do RF022:

Uma revisão pode ser substituída ou deixar de estar
aprovada depois da última validação criptográfica.

Antes de confirmar redundant_verified:

1. Obter os locks necessários sobre cápsula,
   depósito e revisão, conforme a ordem existente.
2. Conferir a identidade atual do conteúdo.
3. Conferir a aprovação correspondente.
4. Conferir a origem aprovada.
5. Conferir tamanho e digest da revisão.
6. Conferir a elegibilidade e expiração aplicáveis.
7. Conferir a identidade do envelope.
8. Conferir os dois registros de cópia verificada.
9. Confirmar o estado em uma única transação.

Não realizar leitura de storage dentro dessa
transação final.

As verificações de storage deverão ter sido
concluídas previamente.

Caso a revisão tenha sido substituída, revogada
ou tenha perdido elegibilidade:

- Não publicar o envelope como memória atual.
- Preservar o estado histórico da tentativa.
- Classificar o resultado como obsoleto.
- Registrar a necessidade de reconciliação ou limpeza.

Uma nova aprovação da mesma revisão não deverá
validar automaticamente uma tentativa antiga sem
conferir os vínculos previstos pelo RF018.

Para mensagens, utilizar somente associações sintéticas
autorizadas neste RF.

Não criar uma funcionalidade comercial de mensagens
apenas para realizar os ensaios.

## 18. Concorrência e idempotência

O sistema deverá suportar múltiplos workers.

Garantir que:

- Dois jobs concorrentes não confirmem resultados
  incompatíveis para o mesmo envelope.
- Uma entrega repetida do job seja segura.
- Uma cópia verificada possa ser aproveitada.
- Uma nova tentativa de transferência não gere
  outro envelope desnecessariamente.
- Somente um resultado válido seja selecionado
  para a associação atual.

Utilizar locks e constraints PostgreSQL.

Não utilizar mutex Ruby como proteção global.

Não manter transações abertas durante transferências.

Quando necessário, utilizar uma reserva persistente
de execução com identificador único da tentativa.

Uma execução antiga não poderá confirmar resultados
em nome de uma execução mais recente.

Caso sejam utilizados prazos de reserva:

- Não assumir que a expiração encerra o processo antigo.
- Invalidar confirmações de executores obsoletos.
- Preservar candidatos de resultado incerto.
- Impedir sobrescrita de objetos já confirmados.

Não depender de afinidade entre workers.

## 19. Enfileiramento durável

Garantir consistência entre o registro persistente
do envelope e o agendamento da replicação.

Reutilizar o mecanismo transacional já adotado
com Solid Queue.

Caso a confirmação da cópia primária seja concluída
e o enfileiramento falhe, o envelope deverá
permanecer identificável para recuperação.

Não depender exclusivamente da memória do processo
para identificar replicações pendentes.

Implementar mecanismo simples de recuperação
de operações não enfileiradas ou abandonadas.

Evitar a introdução de um framework genérico
de outbox quando a infraestrutura existente
atender ao requisito.

Não executar varreduras integrais e frequentes
sobre milhões de registros.

Utilizar consultas indexadas e lotes limitados.

## 20. Falhas de transferência

Distinguir os seguintes cenários:

### 20.1. Falha antes da gravação primária

Se o envelope temporário completo ainda existir:

- Repetir somente a transferência autorizada.
- Preservar seus bytes e digest.

Se o envelope tiver sido perdido:

- Registrar a tentativa incompleta.
- Não tentar reconstruir o envelope com o nonce anterior.

Uma nova criptografia sintética autorizada deverá
utilizar novo nonce e nova tentativa.

### 20.2. Gravação primária com resultado incerto

Antes de realizar nova criptografia:

- Consultar a localização registrada.
- Verificar o objeto encontrado.
- Comparar tamanho e SHA-256.

Se o objeto corresponder, aproveitar a cópia.

Se estiver ausente, distinguir ausência confirmada
de indisponibilidade ou resultado inconclusivo.

Se divergir, bloquear a publicação nessa localização.

Não interpretar indisponibilidade como ausência.

Não considerar uma única resposta de ausência como
prova de que uma gravação anterior não poderá
ser concluída posteriormente.

### 20.3. Falha na replicação secundária

Preservar a cópia primária.

Registrar a falha.

Agendar nova tentativa limitada de transferência.

Não solicitar outro nonce.

Não executar AES-GCM novamente.

### 20.4. Resultado secundário incerto

Verificar a localização de destino.

Se os bytes corresponderem ao digest esperado,
confirmar a cópia existente.

Se houver divergência, impedir a confirmação.

### 20.5. Perda das duas cópias

Não declarar o envelope preservado.

Não reconstruir o envelope com nonce antigo.

Preservar o conteúdo aprovado original, quando existente.

A recuperação de objetos anteriormente preservados
será tratada no RF024 e nos procedimentos de desastre.

## 21. Política de novas tentativas

Reutilizar a estratégia de retry dos workers
e adaptadores existentes.

Utilizar número limitado de tentativas automáticas
para falhas transitórias.

Como referência inicial, permitir até três
execuções de transferência, com intervalo crescente.

Contabilizar separadamente os retries internos
do cliente S3, evitando multiplicação excessiva.

Não repetir automaticamente:

- Falhas permanentes de autorização.
- Divergências de integridade.
- Associação incompatível.
- Revisão obsoleta.
- Localização contendo bytes diferentes.

Após esgotar as tentativas automáticas:

- Preservar o estado da operação.
- Preservar as cópias existentes.
- Permitir recuperação explícita e controlada.

Não criar novos jobs indefinidamente.

Não introduzir uma política global de retry
para todos os domínios da aplicação.

Documentar os valores efetivamente adotados.

## 22. Segregação do worker de replicação

Criar um perfil específico para replicação,
reutilizando o monolito Rails.

Denominação sugerida:

worker-storage

O worker deverá possuir exclusivamente:

- Acesso aos metadados dos envelopes.
- Acesso aos registros de cópias.
- Permissões necessárias sobre a fila.
- Leitura do namespace criptografado primário.
- Gravação e leitura do namespace criptografado
  secundário.
- Permissões específicas para consultar a
  elegibilidade da revisão.

Não disponibilizar ao worker:

- MASTER.
- Capsule Key.
- KEK.
- Segredo de identidade.
- Credencial de reserva de nonces.
- Acesso aos arquivos temporários de plaintext.
- Acesso genérico à tabela de custódia.

Não conceder exclusão definitiva de envelopes.

Não conceder acesso aos namespaces de vídeos
originais sem necessidade.

A API pública e os workers de mídia não deverão
possuir credenciais de acesso aos envelopes.

A administração rotineira não deverá receber
acesso direto ao conteúdo criptografado.

## 23. Segregação PostgreSQL

Reutilizar ou ampliar os papéis existentes
somente quando preservarem o menor privilégio.

Criar papel específico de replicação caso necessário.

Separar:

- Criação do registro inicial pelo perfil criptográfico.
- Atualização dos estados de transferência.
- Consulta administrativa restrita, quando aplicável.
- Autoridade estrutural de migrations.

Proteger por constraints, grants e mecanismos
de imutabilidade:

- Identidade do envelope.
- Associação histórica.
- SHA-256 esperado.
- Tamanho esperado.
- Versões criptográficas.
- Identidade da tentativa.

Os papéis operacionais não deverão poder:

- Alterar a identidade do envelope.
- Substituir o digest esperado.
- Excluir registros históricos indiscriminadamente.
- Truncar tabelas.
- Alterar a estrutura do banco.
- Elevar seus próprios privilégios.

Evitar conceder UPDATE amplo para implementar
transições específicas de estado.

Validar os acessos utilizando conexões reais
dos papéis operacionais.

## 24. Preservação do conteúdo original

Não excluir o vídeo aprovado original ou processado
como consequência da conclusão do RF023.

Preservar as regras de expiração e substituição
existentes.

A conclusão de uma jornada sintética não deverá
alterar as regras comerciais dos depósitos.

Não modificar:

- Estado de pagamento.
- Estado comercial do depósito.
- Data de abertura.
- Prazo de acesso.
- Aprovação existente.

A exclusão do plaintext após preservação definitiva
deverá integrar o futuro fluxo de pagamento e selagem.

A RN-010 exige confirmação do pagamento e
preservação redundante íntegra para selamento.

Não declarar o depósito selado neste RF.

Não criar uma exceção artificial nas regras
de expiração para depósitos reais.

## 25. Artefatos órfãos e reconciliação

Implementar a identificação de tentativas
incompletas ou abandonadas.

Considerar:

- Registro criado sem objeto armazenado.
- Objeto gravado antes da confirmação do estado.
- Transferência interrompida.
- Job perdido.
- Job abandonado.
- Revisão substituída.
- Resultado de gravação incerto.
- Cópia secundária incompleta.

Utilizar os metadados persistentes para reconciliação.

Priorizar a recuperação de cópias existentes
antes de considerar nova criptografia.

Não executar limpeza destrutiva automática
de envelopes com resultado incerto.

Não apagar objetos associados a tentativas ativas.

Não excluir uma cópia íntegra apenas porque
a outra cópia falhou.

A exclusão física de candidatos comprovadamente
órfãos deverá permanecer vinculada a procedimento
controlado, com regras de elegibilidade próprias.

Neste RF, permitir somente a limpeza explícita
dos artefatos sintéticos do ensaio.

Registrar a futura política de limpeza automática
na RT048, sem considerá-la concluída.

## 26. Limites de recursos

Manter processamento incremental com buffers limitados.

Reutilizar o buffer de referência de 64 KiB,
quando adequado ao adaptador de storage existente.

Evitar:

- File.binread de vídeos completos.
- Base64 de envelopes.
- Acumulação integral do ciphertext em memória.
- Duplicação desnecessária de arquivos temporários.
- Filas contendo conteúdo binário.
- Transferências concorrentes ilimitadas.

Utilizar configuração explícita de concorrência
e timeouts compatível com a infraestrutura atual.

Iniciar com um número reduzido de workers
de replicação em DEV.

Não estabelecer a capacidade definitiva de produção.

Documentar:

- Memória observada.
- Espaço temporário necessário.
- Número de transferências realizadas.
- Volume transferido.
- Tempo observado no ensaio.

Não extrapolar uma medição isolada para milhões
de vídeos ou para a capacidade comercial.

## 27. Auditoria e observabilidade

Registrar eventos relevantes:

- Registro do envelope.
- Confirmação da cópia primária.
- Confirmação da cópia secundária.
- Preservação redundante confirmada.
- Falha de transferência.
- Divergência de integridade.
- Resultado de gravação incerto.
- Reconciliação.
- Invalidade da revisão.
- Esgotamento de novas tentativas.

Utilizar:

- UUIDs internos.
- Papel do storage.
- Estado.
- Código de erro sanitizado.
- Data e hora.
- Identificador de correlação.

Não registrar:

- Chaves criptográficas.
- Conteúdo dos vídeos.
- Conteúdo das mensagens.
- Envelope completo.
- Credenciais.
- URLs contendo informações de autenticação.

Não criar auditoria individual para cada bloco
de bytes transferido.

Não adicionar nova plataforma de observabilidade
neste requisito.

## 28. Contratos HTTP

Não criar endpoints públicos para:

- Upload de envelopes criptografados.
- Replicação.
- Download de ciphertext.
- Descriptografia.
- Recuperação de memórias.
- Exclusão de cópias.

Neste RF, utilizar serviços internos, jobs
e roteiros sintéticos controlados.

Não criar endpoints administrativos apenas
para viabilizar os testes.

A futura interface administrativa de monitoramento
poderá consultar os estados de preservação,
conforme requisitos próprios.

Manter as versões dos contratos existentes
se nenhuma operação HTTP for modificada:

- OpenAPI público: 1.11.0.
- OpenAPI administrativo: 1.14.0.

Versão da aplicação: 0.23.0.

## 29. Disponibilidade comercial

Manter as projeções existentes:

- Catálogo público: commercial_available: false.
- Administração: commercially_available: false.

Não habilitar a comercialização com base
na existência de duas cópias verificadas.

Preservar os bloqueios:

- RT042: confirmação independente da Capsule Key.
- RT043: orçamento criptográfico definitivo.
- RT044: durabilidade e fencing.
- RT045: recuperação da autoridade de nonces.

O RF023 deverá executar exclusivamente com
material sintético em DEV e TEST.

Não transformar uma configuração de teste em
um bypass para operações comerciais.

## 30. Testes obrigatórios

Seguir a estratégia de testes do AGENTS.md.

Executar testes direcionados e uma regressão
padrão ao concluir.

### 30.1. Persistência

Validar:

- Criação do envelope.
- Criação das duas cópias.
- Associação com cápsula e depósito.
- Identidade permanente da revisão.
- Unicidade da tentativa.
- Unicidade por papel de storage.
- Constraints de tamanho.
- Constraints de SHA-256.
- Imutabilidade dos metadados.
- Transições válidas de estado.
- Rejeição de associações incompatíveis.

### 30.2. Armazenamento real

Utilizar as duas instâncias SeaweedFS existentes.

Validar:

- Gravação primária.
- Replicação secundária.
- Leitura de ambas as cópias.
- Igualdade binária.
- SHA-256 igual ao digest esperado.
- Tamanho igual ao esperado.
- Privacidade dos objetos.
- Independência lógica das duas cópias.

Não comprovar redundância exclusivamente
com mocks dos adaptadores.

### 30.3. Integração criptográfica

Validar:

- Envelope produzido pelo RF022.
- Uma reserva por operação AES-GCM.
- Nenhuma reserva durante a replicação.
- Nenhuma reserva durante reenvios.
- Autenticação independente dos envelopes
  recuperados de ambos os storages.
- Preservação dos vetores oficiais.

O worker de replicação deverá executar sem
montagens ou credenciais criptográficas.

### 30.4. Falhas e novas tentativas

Validar:

- Storage primário indisponível.
- Storage secundário indisponível.
- Falha de leitura.
- Falha de escrita.
- Transferência interrompida.
- Objeto truncado.
- Objeto divergente.
- Resultado incerto após gravação.
- Encerramento do worker.
- Reentrega do job.
- Falha de enfileiramento.
- Recuperação de operação abandonada.
- Esgotamento de retries.

Confirmar que a cópia íntegra existente
é preservada em todos os cenários aplicáveis.

### 30.5. Concorrência

Validar utilizando PostgreSQL real:

- Dois jobs para o mesmo envelope.
- Execução concorrente por workers distintos.
- Confirmação única da preservação.
- Rejeição de confirmação obsoleta.
- Ausência de sobrescrita lógica.
- Aproveitamento de cópia já verificada.

Não executar novamente o teste de 10.000 nonces
do RF021, salvo alteração relevante na autoridade.

### 30.6. Revisão aprovada

Validar:

- Original aprovado.
- Resultado processado aprovado.
- Revisão substituída durante a criptografia.
- Revisão substituída durante a replicação.
- Aprovação revogada antes da confirmação final.
- Expiração antes da confirmação.
- Associação divergente.
- Reaprovação conforme o contrato RF018.

Demonstrar que uma revisão obsoleta não pode
ser confirmada como memória atual.

Executar pelo menos uma jornada integrada com
resultado de vídeo processado aprovado, pois
o RF022 exercitou esse caminho somente em RSpec.

Reutilizar fixtures pequenas e válidas sempre
que suficientes para o ensaio.

### 30.7. Integridade

Validar:

- Digest correto no primário.
- Digest correto no secundário.
- Tamanho divergente.
- Digest divergente.
- ETag incompatível com SHA-256.
- HEAD bem-sucedido com bytes adulterados.
- Troca de envelope entre objetos.
- Tentativa de sobrescrita com conteúdo diferente.

Não confirmar redundância quando uma das
cópias não possuir integridade comprovada.

### 30.8. Segregação

Validar com credenciais reais:

- Acesso do perfil criptográfico ao primário.
- Leitura primária pelo worker de replicação.
- Gravação secundária pelo worker de replicação.
- Ausência de acesso à custódia.
- Ausência de acesso à autoridade de nonces.
- Ausência de acesso público aos envelopes.
- Ausência de permissão genérica de exclusão.
- Proteção dos metadados imutáveis.

### 30.9. Jornada integrada DEV

Executar:

1. Criar cápsula sintética.
2. Provisionar Capsule Key sintética.
3. Inicializar a autoridade de nonces.
4. Preparar vídeo aprovado.
5. Produzir o envelope pelo RF022.
6. Registrar seu tamanho e SHA-256.
7. Armazenar no primário.
8. Verificar a cópia primária.
9. Interromper ou indisponibilizar o secundário.
10. Executar a replicação.
11. Confirmar falha segura.
12. Confirmar preservação do primário.
13. Restabelecer o secundário.
14. Reexecutar a replicação.
15. Verificar as duas cópias.
16. Confirmar igualdade binária.
17. Conferir os contadores RF021.
18. Confirmar ausência de nova criptografia.
19. Confirmar a revisão atual.
20. Confirmar redundant_verified.
21. Confirmar preservação do vídeo aprovado.
22. Confirmar que o depósito não foi selado.
23. Confirmar indisponibilidade comercial.

Executar também uma jornada de mensagem sintética
utilizando o mesmo mecanismo de armazenamento.

Utilizar a mesma Capsule Key para o vídeo
e a mensagem da respectiva cápsula.

### 30.10. Ensaio de tamanho representativo

Executar pelo menos uma preservação redundante
com envelope produzido a partir de conteúdo
sintético de aproximadamente 40 MB.

Registrar:

- Tamanho do plaintext.
- Tamanho do envelope.
- Tamanho das duas cópias.
- SHA-256 esperado.
- Resultado das verificações.
- Consumo de reservas.
- Volume transferido.
- Tempo observado.

Não executar testes extensivos de carga.

### 30.11. Qualidade

Ao concluir:

- Executar regressão padrão RSpec.
- Executar RuboCop.
- Executar Brakeman.
- Validar os contratos OpenAPI existentes.
- Validar configuração Docker Compose.
- Executar os testes especializados de storage
  pertinentes à alteração do RF023.

Reutilizar imagens e dependências existentes.

Não reconstruir FFmpeg, FFprobe ou ImageMagick
sem necessidade direta.

Não repetir indiscriminadamente testes de
autenticação, recuperação ou mídia já comprovados.

## 31. Atualização obrigatória das pendências

Consolidar no TECHNICAL_REVIEW_BACKLOG.md as
pendências discutidas após os RF021 e RF022.

Preservar os identificadores e títulos existentes.

Não criar registros duplicados.

### RT016 — Divergência documental da PD-21

Regularizar a referência no índice oficial,
utilizando as decisões efetivamente documentadas.

Não aprovar políticas de recuperação ainda pendentes.

### RT041 — Auditoria abrangente

Incluir validação integrada de:

- Custódia.
- Autoridade de nonces.
- Criptografia.
- Replicação.
- Integridade.
- Falhas e recuperação.
- Segregação.
- Preservação das regras comerciais.

Preservar a execução da auditoria no marco próprio.

### RT042 — Confirmação da Capsule Key

Preservar como bloqueio da utilização de
memórias reais.

Incluir procedimento futuro de correção segura
de uma chave provisionada incorretamente.

Não implementar esse procedimento neste RF.

### RT043 — Orçamento criptográfico definitivo

Incluir:

- Fundamentação dos limites do AES-GCM.
- Volume autenticado acumulado.
- Quantidade de operações.
- Tentativas de autenticação inválidas.
- Risco agregado entre cápsulas.
- Margem operacional e política de esgotamento.

Os limites de 512 TiB e 2^26 reservas continuam
candidatos de dimensionamento em DEV e TEST.

### RT044 — Durabilidade e fencing

Incluir:

- Exclusão de escritores obsoletos.
- Processos que mantêm reservas antigas em memória.
- Prevenção de autoridades simultâneas.
- Proteção e independência do checkpoint externo.
- Comportamento após queda de rede.
- Retomada após reinício.
- Isolamento de comandos Docker entre DEV e TEST.

Testar futuramente que comandos de um ambiente
não recriem dependências de outro.

### RT045 — Recuperação da autoridade

Incluir:

- Perda física do servidor.
- Perda física do volume.
- Restauração e PITR.
- Preservação dos contadores e identidades.
- Recuperação dos arquivos secretos.
- Reconciliação com o PostgreSQL principal.
- Bloqueio em continuidade incerta.
- Recuperação de conectividade sem reinício.
- Validação do ponto de controle externo.

### RT046 — Compromissos comerciais

Incluir:

- Capacidade necessária antes de aceitar pagamentos.
- Orçamento para vídeos e mensagens.
- Margem para novas tentativas.
- Compromissos pendentes.
- Restrição de novas vendas.
- Preservação da capacidade dos depósitos pagos.

### RT047 — Capacidade da autoridade

Incluir:

- Latência de reserva.
- Throughput.
- Contenção por chave efetiva.
- Concorrência entre múltiplas cápsulas.
- Comportamento sob carga prolongada.
- Impacto da durabilidade na capacidade.

### RT048 — Publicação, reconciliação e órfãos

Atualizar com as entregas efetivas do RF023.

Preservar como pendentes os pontos não resolvidos:

- Limpeza automática segura de órfãos.
- Reconciliação de falhas de produção.
- Proteção física contra sobrescrita.
- Homologação de durabilidade.
- Integração definitiva com a selagem.

Registrar a evidência da revalidação transacional
da revisão quando implementada e testada.

Não declarar toda a RT048 resolvida automaticamente.

### RT049 a RT051

Preservar os títulos e vínculos efetivos
existentes no repositório.

Complementar as pendências correspondentes com:

- Integração comercial da mensagem privada.
- Selagem após pagamento e redundância.
- Descriptografia autorizada.
- Memória com diferentes tamanhos de arquivo.
- Concorrência entre workers criptográficos.
- Concorrência entre workers de replicação.
- CPU, throughput e espaço temporário.
- Banda utilizada pelas verificações integrais.
- Recuperação de operações abandonadas.

Registrar explicitamente quais complementos
foram incorporados a cada identificador.

Não executar a homologação abrangente neste RF.

## 32. Fora do escopo

Não implementar:

- Novo algoritmo criptográfico.
- Alterações no Capsule Key Manager.
- Alteração do formato de envelope v1.
- Alteração da receita HKDF.
- Alteração da política de nonces.
- Rotação de chaves.
- Confirmação independente da Capsule Key.
- Novos fornecedores de storage.
- Terceira cópia obrigatória.
- Verificação periódica integral de todo o acervo.
- Recuperação automática de cópias históricas.
- Migração para armazenamento frio.
- Object Lock de produção.
- Exclusão automática de conteúdo preservado.
- Exclusão do plaintext aprovado.
- Pagamentos.
- Selagem comercial.
- Abertura de cápsulas.
- Descriptografia pública.
- Download de memórias.
- Interface gráfica.
- Auditoria abrangente.
- DR Kit completo.

A verificação periódica de integridade e a
recuperação controlada das cópias preservadas
serão tratadas no RF024.

## 33. Documentação

Atualizar os documentos efetivamente afetados:

- README.
- CHANGELOG.
- ARCHITECTURE.md.
- SECURITY.md.
- CAPSULE_API_INTEGRATION.md.
- Documentação do banco de dados.
- Documentação de privilégios PostgreSQL.
- Documentação dos adaptadores de storage.
- Guia operacional de replicação.
- TECHNICAL_REVIEW_BACKLOG.md.
- PENDING_DECISIONS.md, quando aplicável.

Criar uma ADR específica para a preservação
redundante, utilizando o próximo identificador.

Documentar:

- Uma criptografia por tentativa.
- Duas cópias binariamente idênticas.
- Digest confiável do envelope.
- Catálogo persistente.
- Máquina de estados.
- Transferência e replicação.
- Idempotência.
- Reconciliação.
- Limitações de imutabilidade do fornecedor.
- Segregação de processos.
- Revalidação da revisão.
- Preservação do plaintext.
- Restrições de DEV e TEST.

Não declarar fornecedores definitivos aprovados.

Não declarar PD-01, PD-08, PD-09 ou PD-21
integralmente resolvidas.

Não declarar a preservação física de produção
homologada.

## 34. Critérios de aceitação

O RF023 será considerado concluído em DEV quando:

- Os dois storages existentes estiverem integrados.
- O catálogo de envelopes estiver implementado.
- O catálogo de cópias estiver implementado.
- Os metadados esperados forem persistidos
  antes das transferências.
- O envelope for gravado no primário.
- A replicação assíncrona estiver funcional.
- As duas cópias forem binariamente idênticas.
- Ambas possuírem SHA-256 verificado.
- Falhas de replicação não gerarem novas cifras.
- Nonces não forem consumidos durante transferências.
- Resultados incertos forem reconciliáveis.
- Operações concorrentes forem seguras.
- Revisões obsoletas não forem confirmadas.
- O worker de replicação não acessar chaves.
- O worker de replicação não acessar nonces.
- Os objetos permanecerem privados.
- O conteúdo aprovado for preservado.
- Nenhum depósito for selado.
- A comercialização permanecer desabilitada.
- As jornadas integradas estiverem aprovadas.
- As pendências RF021 e RF022 estiverem consolidadas.
- Os testes aplicáveis estiverem aprovados.
- A documentação estiver atualizada.

A conclusão em DEV não autoriza armazenamento
de memórias reais para comercialização.

## 35. Relatório final

Apresentar:

- Resumo da implementação.
- Arquivos criados e modificados.
- Migrations e estrutura do banco.
- Catálogo de envelopes.
- Catálogo das cópias.
- Máquina de estados.
- Estratégia de imutabilidade.
- Organização das chaves S3.
- Serviço de gravação primária.
- Job de replicação.
- Política de retries.
- Reconciliação de gravações incertas.
- Tratamento de concorrência.
- Revalidação transacional da revisão.
- Segregação dos processos.
- Permissões PostgreSQL e S3 efetivas.
- Evidências das duas cópias verificadas.
- Evidências de igualdade binária.
- Evidências de preservação dos nonces.
- Resultados dos ensaios de falha.
- Resultado da jornada com vídeo processado.
- Resultado da jornada de mensagem.
- Medições observadas no ensaio representativo.
- Resultado da regressão.
- Resultado do RuboCop e Brakeman.
- Pendências RF021 e RF022 atualizadas.
- Limitações encontradas.
- Documentação atualizada.
- Versão final da aplicação.
- Versões dos contratos OpenAPI.

Distinguir claramente funcionalidades implementadas,
testes executados e homologações futuras.

Não implementar requisitos posteriores.