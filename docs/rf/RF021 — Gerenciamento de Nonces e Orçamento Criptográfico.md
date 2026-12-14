# RF021 — Gerenciamento de Nonces e Orçamento Criptográfico

## 1. Identificação

- Projeto: Capsule API.
- Requisito: RF021.
- Versão da aplicação: 0.21.0.
- Versão OpenAPI administrativo: 1.14.0.
- Dependência: RF020 concluído.
- Ambientes de implementação: DEV e TEST.

## 2. Objetivo

Implementar a autoridade operacional responsável pela
reserva de nonces exclusivos e pelo controle do orçamento
criptográfico de cada Capsule Key.

A implementação deverá suportar múltiplos processos
e workers concorrentes, garantindo que um nonce reservado
nunca seja reutilizado sob a mesma chave efetiva.

Considerar como referência de dimensionamento:

- 5 milhões de vídeos por cápsula.
- 5 milhões de mensagens por cápsula.
- Possibilidade de expansão para 10 milhões de depósitos.
- Vídeos com tamanho de referência de até 40 MB.
- Uma única Capsule Key por cápsula.

A capacidade de expansão dependerá do orçamento restante,
dos tamanhos efetivos e das tentativas de criptografia.

Não implementar a criptografia operacional de vídeos
ou mensagens neste requisito.

## 3. Documentação de referência

Consultar AGENTS.md, as skills aplicáveis e os documentos:

- NONCE_MANAGEMENT.md
- CRYPTOGRAPHIC_CONTRACT.md
- ENCRYPTION_FORMAT.md
- CAPSULE_KEY_CUSTODY.md
- CAPSULE_API_INTEGRATION.md
- KEY_RECOVERY.md
- CRYPTO_VALIDATION.md
- SECURITY.md
- ARCHITECTURE.md
- PENDING_DECISIONS.md

Consultar também:

- ADR-013, referente à custódia das Capsule Keys.
- Documentação da identidade efetiva implementada no RF020.
- Documentação de privilégios PostgreSQL.
- Registro de pendências técnicas.

Preservar a compatibilidade com o contrato criptográfico v1.

## 4. Estratégia de geração dos nonces

Utilizar nonces sequenciais de 96 bits.

Cada Capsule Key efetiva possuirá uma única sequência,
compartilhada por todas as operações de criptografia
realizadas com seus bytes.

A sequência deverá:

- Iniciar com contador zero.
- Incrementar atomicamente a cada reserva.
- Emitir o primeiro nonce com valor 1.
- Nunca emitir o nonce zero.
- Utilizar representação binária de 12 bytes.
- Utilizar unsigned big-endian.
- Preservar zeros iniciais.
- Nunca retroceder.
- Nunca reiniciar automaticamente.
- Nunca realizar wraparound.

Exemplos de representação hexadecimal:

Contador 1:
000000000000000000000001

Contador 2:
000000000000000000000002

Contador 255:
0000000000000000000000ff

Contador 256:
000000000000000000000100

Esses exemplos representam valores sintéticos.

Não utilizar:

- Timestamp como nonce.
- UUID como nonce.
- Nonce aleatório como fallback.
- Contador independente por worker.
- Contador independente por depósito.
- Contador independente para vídeo e mensagem.
- Reinicialização de sequência após reinício.
- Reutilização de reservas anteriores.

O contador interno de blocos do AES-GCM continuará
sob responsabilidade da biblioteca criptográfica.

## 5. Identidade efetiva da Capsule Key

Reutilizar a identidade HMAC-SHA256 implementada
no RF020.

O namespace de nonces deverá estar associado à
identidade dos bytes efetivos da Capsule Key.

Não utilizar isoladamente como namespace:

- UUID da cápsula.
- Master ID.
- Key generation.
- Identificador da KEK.
- Ciphertext produzido pelo AES-KWP.
- Identificador do processo ou worker.

A alteração da KEK não deverá alterar a identidade
efetiva da Capsule Key.

A recuperação determinística de uma Capsule Key
deverá preservar seu namespace histórico.

A autoridade de nonces deverá rejeitar associações
incompatíveis ou duplicadas.

Uma nova representação encapsulada da mesma chave
não autoriza uma nova sequência.

A alteração de um rótulo de geração não autoriza
a reinicialização do contador.

Preservar a continuidade do segredo de identidade
definido no RF020.

Não implementar sua rotação neste requisito.

## 6. Autoridade independente de nonces

Implementar uma instância PostgreSQL dedicada
ao gerenciamento de nonces e orçamento criptográfico.

A autoridade deverá estar separada do domínio
de restauração do PostgreSQL principal.

Utilizar:

- PostgreSQL.
- Docker Compose.
- A mesma base de código Rails.
- Conexão de banco dedicada.
- Credenciais independentes.
- Volume persistente independente.
- Migrations próprias.
- Papéis PostgreSQL específicos.

Não adicionar:

- Redis.
- Sidekiq.
- Microsserviços.
- Kafka.
- Bancos de dados de outras tecnologias.

A Capsule API deverá acessar a autoridade por
meio de um serviço interno e conexão dedicada.

Não implementar uma API HTTP pública para reserva.

Não implementar um serviço HTTP adicional quando
uma conexão PostgreSQL dedicada for suficiente.

O PostgreSQL de nonces não deverá armazenar:

- MASTER.
- KEK.
- Capsule Keys.
- Capsule Keys encapsuladas.
- Segredo HMAC de identidade.
- Dados pessoais dos usuários.
- Vídeos.
- Mensagens.
- Informações financeiras.

Armazenar somente os dados necessários à identidade
efetiva, associação histórica e controle das reservas.

A separação em DEV será lógica e operacional.

Não declarar que dois containers executados no mesmo
host representam redundância física de produção.

## 7. Configuração da autoridade

Adicionar configuração explícita para a conexão
com o PostgreSQL de nonces.

Utilizar a convenção de configuração existente
no projeto para conexões e segredos.

A configuração deverá distinguir:

- Ambiente criptográfico.
- Endereço do banco.
- Nome do banco.
- Credencial operacional.
- Identidade da autoridade.
- Política criptográfica aplicada.

Não utilizar a conexão principal como fallback.

Se a configuração estiver ausente ou inválida,
as operações de reserva deverão permanecer bloqueadas.

A indisponibilidade da autoridade não deverá
interromper funcionalidades sem dependência
de novas operações criptográficas.

DEV e TEST deverão possuir dados, credenciais
e autoridades independentes.

STAGING e PROD permanecerão desabilitados para
reservas operacionais até homologação própria.

## 8. Estrutura de persistência

Criar a tabela principal na autoridade:

capsule_nonce_states

Estrutura mínima:

- id: UUID.
- key_identity: bytea.
- capsule_uuid: UUID.
- environment: texto.
- crypto_version: inteiro.
- key_generation: inteiro.
- policy_version: inteiro.
- last_reserved_nonce: bigint.
- reserved_operations: bigint.
- consumed_blocks: bigint.
- write_state: texto.
- created_at: timestamp.
- updated_at: timestamp.

Utilizar representação inteira para os contadores.

O tipo bigint é suficiente para os limites
operacionais definidos neste RF.

A serialização final continuará produzindo
nonces de exatamente 96 bits.

Não truncar, converter por ponto flutuante
ou perder precisão dos contadores.

Aplicar:

- Chave primária.
- NOT NULL.
- Unicidade da identidade efetiva.
- Unicidade da associação histórica aplicável.
- Identidade HMAC com exatamente 32 bytes.
- Valores não negativos.
- Ambiente válido.
- Versões suportadas.
- Limites operacionais.
- Consistência entre o contador e as reservas.
- Estados de escrita reconhecidos.

Como os registros pertencem a bancos independentes,
não criar uma falsa garantia de integridade referencial
por meio de associações Active Record entre bancos.

A associação deverá ser validada explicitamente
utilizando os registros imutáveis do RF019 e RF020.

Não armazenar uma linha obrigatória para cada bloco
processado.

Não criar um histórico de milhões de registros
por reserva apenas para calcular totais.

Os totais monotônicos deverão constituir o estado
autorizado da política de utilização.

Estruturas auxiliares somente serão adicionadas
quando necessárias à segurança ou recuperação.

## 9. Inicialização da sequência

A inicialização deverá ser uma operação explícita
e autorizada.

Não criar automaticamente uma sequência quando
uma chave for utilizada pela primeira vez.

Não inicializar uma sequência ausente como
mecanismo de recuperação.

Para iniciar uma sequência, exigir:

- Parâmetros históricos válidos do RF019.
- Custódia operacional existente no RF020.
- Identidade efetiva consistente.
- Ambiente correspondente.
- Autoridade inicializada e autorizada.
- Política criptográfica conhecida.
- Evidência de que a chave ainda não possui
  histórico de operações criptográficas.

Neste RF, a inicialização será permitida somente
para cápsulas sintéticas elegíveis em DEV e TEST.

A operação deverá ser idempotente.

Se o estado já existir, retornar o estado existente,
sem modificar os contadores.

Se a identidade estiver associada a outra cápsula,
rejeitar a operação.

Se houver dúvida sobre utilização histórica,
bloquear a inicialização.

Não confundir ausência de registro com ausência
de utilização anterior da chave.

Não implementar inicialização automática durante:

- Startup.
- Migration.
- Reinício de container.
- Reinício de worker.
- Recuperação de backup.
- Falha de conexão.

## 10. Estados operacionais

Implementar os estados necessários para distinguir:

- Active.
- Suspended.
- Read only.
- Exhausted.

Active:

Permite reservas em ambiente autorizado e dentro
dos limites aplicáveis.

Suspended:

Bloqueia temporariamente novas reservas enquanto
uma indisponibilidade ou recuperação é analisada.

Read only:

Bloqueia novas reservas quando a continuidade
histórica não puder ser demonstrada.

Exhausted:

Bloqueia novas reservas por esgotamento do
orçamento criptográfico aplicável.

Documentar as transições permitidas.

O estado active da autoridade não significa que
a Capsule Key está confirmada criptograficamente.

Preservar a pendência RT042.

Neste RF, somente reservas sintéticas de validação
poderão ser realizadas.

A futura criptografia operacional exigirá também
as demais condições de autorização da cápsula.

Não implementar endpoint administrativo genérico
para redefinir estados ou contadores.

A passagem de um estado bloqueado para active
não deverá ocorrer automaticamente após a simples
restauração da conexão.

## 11. Política de orçamento criptográfico

Implementar uma política versionada para o
orçamento de utilização da Capsule Key.

Utilizar como candidato de dimensionamento:

- Policy version: 1.
- Reservas máximas: 2^26.
- Reservas máximas decimais: 67.108.864.
- Blocos autenticados máximos: 2^45.
- Blocos máximos decimais: 35.184.372.088.832.
- Tamanho de cada bloco: 16 bytes.
- Orçamento teórico: 512 TiB.
- Orçamento teórico em bytes: 562.949.953.421.312.
- Plaintext máximo por operação: 2^30 bytes.
- Nonce: 12 bytes.
- AAD v1: 55 bytes.
- Tag de autenticação: 16 bytes.

Os limites acima substituem o candidato anterior
de 2^24 reservas e 2^32 blocos para dimensionamento
em DEV e TEST.

Não declarar esses novos limites homologados
para produção.

Não disponibilizar edição arbitrária desses valores
pela administração.

A política deverá ser centralizada e testável.

Os testes de fronteira poderão utilizar políticas
sintéticas menores sem modificar os limites
operacionais versionados.

Não alterar a política de uma chave existente
automaticamente durante atualizações de software.

A futura alteração de política deverá preservar
todos os valores históricos consumidos.

## 12. Cálculo do orçamento por operação

Utilizar a fórmula prevista no NONCE_MANAGEMENT.md:

blocos_conteudo = ceil(tamanho_plaintext / 16)

blocos_aad = ceil(55 / 16)

blocos_comprimento = 1

blocos_reserva =
  blocos_conteudo +
  blocos_aad +
  blocos_comprimento

Portanto:

blocos_reserva = ceil(tamanho_plaintext / 16) + 5

Realizar todos os cálculos com aritmética inteira.

Exemplo:

Vídeo de 40.000.000 bytes.

Blocos de conteúdo:
2.500.000

Blocos adicionais:
5

Blocos debitados:
2.500.005

Nonces reservados:
1

Uma mensagem deverá consumir seu próprio nonce
e orçamento correspondente ao seu tamanho.

Vídeos e mensagens deverão compartilhar o mesmo
orçamento acumulado da Capsule Key.

Não confundir orçamento criptográfico com:

- Espaço ocupado no Object Storage.
- Quantidade de réplicas.
- Tamanho do banco de dados.
- Largura de banda.
- Quantidade de usuários.

## 13. Serviço interno de reserva

Implementar um serviço interno equivalente a:

CapsuleCryptography::NonceAuthority.reserve

Adequar a nomenclatura ao padrão existente.

O serviço deverá receber:

- Referência autorizada da chave.
- Associação histórica esperada.
- Finalidade: vídeo ou mensagem.
- Tamanho exato do plaintext.
- Identificação não secreta da tentativa,
  quando necessária para correlação.

O serviço deverá:

1. Validar o ambiente.
2. Validar a identidade efetiva.
3. Validar a associação histórica.
4. Validar a política aplicável.
5. Validar o tamanho do conteúdo.
6. Calcular os blocos necessários.
7. Localizar o estado autorizado.
8. Validar o estado de escrita.
9. Reservar atomicamente o próximo contador.
10. Debitar a quantidade de operações.
11. Debitar o orçamento de blocos.
12. Confirmar o commit durável.
13. Produzir o nonce de 12 bytes.
14. Disponibilizar o resultado ao chamador interno.

Não entregar o nonce antes da confirmação
do commit da reserva.

O resultado deverá conter somente o material
necessário à futura operação criptográfica.

Não utilizar respostas HTTP para entregar nonces
a usuários ou administradores.

Não disponibilizar um objeto de reserva que possa
ser persistido e posteriormente reentregue por fila.

## 14. Atomicidade e concorrência

A reserva deverá ocorrer em uma única transação
na autoridade de nonces.

Utilizar operação atômica equivalente a:

- Bloqueio da linha autorizada.
- Conferência dos limites.
- Incremento do contador.
- Incremento das reservas.
- Débito dos blocos.
- Confirmação da transação.

Preferir um mecanismo PostgreSQL simples
com garantias explícitas de concorrência.

Evitar transações distribuídas entre o PostgreSQL
principal e a autoridade.

Não depender de:

- Mutex Ruby como proteção global.
- Locks locais de processo.
- Contadores em memória.
- Estado compartilhado por arquivos temporários.
- Afinidade entre worker e cápsula.

Dois ou mais processos poderão reservar nonces
simultaneamente para a mesma Capsule Key.

Cada reserva confirmada deverá receber um valor
diferente.

A concorrência não poderá permitir a ultrapassagem
do orçamento máximo.

Reservas de cápsulas distintas não deverão disputar
um bloqueio global desnecessário.

A transação não deverá permanecer aberta durante
criptografia, transferência de arquivos ou
processamento de vídeo.

## 15. Durabilidade das reservas

Utilizar tabelas persistentes do PostgreSQL.

Não utilizar:

- UNLOGGED.
- Tabelas temporárias.
- Configurações que dispensem a confirmação
  durável da reserva.

Verificar as configurações relevantes de:

- fsync.
- synchronous_commit.
- full_page_writes.

Não alterar essas configurações para obter
ganho de desempenho sacrificando durabilidade.

Documentar o domínio de durabilidade efetivamente
alcançado pelo ambiente DEV.

Um commit local confirmado não significa que
a reserva sobreviverá à perda física de todo
o armazenamento da autoridade.

A durabilidade física, replicação e recuperação
de produção permanecem sujeitas à homologação.

## 16. Falhas, cancelamentos e novas tentativas

Uma reserva confirmada será considerada consumida
independentemente do resultado posterior.

Exemplos:

- Falha do worker.
- Cancelamento.
- Reinício do processo.
- Falha durante criptografia.
- Falha durante armazenamento.
- Perda da resposta da autoridade.
- Timeout após commit.
- Resultado operacional incerto.

Não devolver o nonce à sequência.

Não devolver os blocos debitados.

Não reduzir reserved_operations.

Não reduzir consumed_blocks.

Não implementar endpoint de liberação de nonce.

Uma nova tentativa que volte a criptografar
deverá realizar uma nova reserva.

Se houver incerteza sobre o commit, não utilizar
o nonce associado à tentativa incerta.

Após restabelecer comunicação com a autoridade
válida, reconciliar seu estado antes de realizar
novas reservas.

Se o tamanho real do conteúdo divergir do tamanho
reservado, a futura operação de criptografia
deverá ser interrompida.

Uma reserva confirmada não poderá ser ampliada
posteriormente para autorizar mais conteúdo.

Documentar esse contrato para o RF022.

## 17. Replicação e idempotência futura

Distinguir:

- Repetição de uma operação de criptografia.
- Repetição de uma operação de armazenamento.

Se um envelope criptográfico válido já existir,
a futura replicação deverá copiar os mesmos bytes.

Não reservar novo nonce para:

- Replicar um arquivo criptografado.
- Reenviar o mesmo envelope ao storage.
- Restaurar uma cópia do envelope.
- Verificar o SHA-256.
- Ler um envelope existente.

Se for necessário executar novamente o AES-GCM,
utilizar uma nova reserva.

Não utilizar uma chave de idempotência para
devolver um nonce anteriormente consumido.

A idempotência dos resultados criptografados
será tratada no RF022 e RF023.

Não implementar armazenamento de envelopes
neste requisito.

## 18. Proteção contra retrocesso

A restauração do PostgreSQL principal não deverá
restaurar automaticamente a autoridade de nonces.

Manter separados:

- Volumes.
- Credenciais.
- Migrations.
- Procedimentos de backup.
- Procedimentos de restauração.
- Ciclo operacional da autoridade.

Não incluir a restauração da autoridade no comando
convencional de restauração do banco principal.

Em caso de:

- PITR.
- Restauração de backup.
- Failover.
- Clone de infraestrutura.
- Perda da autoridade.
- Perda de continuidade histórica.

Suspender novas reservas até que a autoridade
válida seja identificada.

Não utilizar como mecanismo de reconstrução:

- Maior nonce encontrado nos storages.
- Contagem de vídeos existentes.
- Contagem de depósitos.
- Data da última operação.
- Data da restauração.
- Contadores recuperados de backups antigos.
- Identificador de uma nova instância Docker.

Essas informações podem ignorar reservas que foram
consumidas, mas nunca produziram arquivos.

Se não for possível comprovar a continuidade
histórica, a Capsule Key deverá permanecer
bloqueada para novas criptografias.

A futura leitura de envelopes históricos não
dependerá da disponibilidade do contador.

## 19. Exclusão de escritores obsoletos

Implementar e documentar um modelo inicial de
autoridade única, sem failover automático.

Em DEV:

- Uma instância autorizada do PostgreSQL de nonces.
- Múltiplos processos clientes, quando necessário.
- Credenciais próprias de reserva.
- Nenhuma autoridade alternativa automática.
- Nenhuma promoção automática de snapshots.

Definir procedimento de manutenção contendo:

1. Suspender novas reservas.
2. Interromper processos que possam realizar cifras.
3. Invalidar conexões e credenciais obsoletas,
   quando aplicável.
4. Descartar reservas mantidas em memória.
5. Verificar a autoridade de destino.
6. Verificar os totais históricos.
7. Autorizar explicitamente a retomada,
   somente quando a continuidade for demonstrada.

Não considerar um identificador de instância,
token ou epoch armazenado somente no banco
restaurado como prova suficiente contra rollback.

A restauração conjunta de um banco e de seus
metadados pode restaurar ambos para um estado antigo.

Não afirmar que a aplicação consegue detectar
automaticamente toda restauração ou clonagem
de infraestrutura.

Não implementar failover automático neste RF.

Registrar a necessidade de fencing efetivo
na infraestrutura de produção.

O RF022 deverá integrar a exclusão de processos
antigos também ao caminho efetivo de criptografia.

Apenas impedir novas reservas não é suficiente
para invalidar uma reserva anteriormente entregue
a um processo ainda em execução.

Não permitir a utilização de chaves reais até
a homologação desse mecanismo.

## 20. Continuidade e perda da autoridade

Documentar três cenários distintos.

### 20.1. Banco principal restaurado

A autoridade de nonces permanece intacta.

As novas reservas somente poderão continuar
após reconciliação das associações históricas
e exclusão de processos obsoletos.

Nenhum contador deverá retroceder.

### 20.2. Autoridade temporariamente indisponível

Bloquear novas reservas.

Não utilizar contadores locais como fallback.

Não iniciar outra autoridade vazia.

A retomada dependerá da confirmação de que
a mesma autoridade válida continua íntegra
e de que não houve perda de estado.

### 20.3. Autoridade perdida ou restaurada sem prova
de continuidade

Bloquear novas reservas.

Não reconstruir os totais a partir de estimativas.

Não utilizar a recuperação da Capsule Key
como justificativa para reiniciar a sequência.

A eventual introdução de uma nova chave efetivamente
independente exigirá um procedimento próprio
e evolução aprovada do contrato criptográfico.

Não implementar esse procedimento neste RF.

## 21. Controle de capacidade

Calcular separadamente:

- Percentual de reservas consumidas.
- Percentual de blocos consumidos.
- Quantidade de reservas restantes.
- Quantidade de blocos restantes.

Utilizar o indicador mais restritivo.

Aplicar os níveis:

- Menor que 70%: normal.
- A partir de 70%: warning.
- A partir de 90%: critical.
- Orçamento sem capacidade para novas operações:
  exhausted.

O sistema deverá recusar uma reserva que ultrapasse
qualquer um dos limites autorizados.

Uma reserva que atinja exatamente o limite
poderá ser aceita, desde que seja válida.

Não arredondar percentuais de maneira que permita
ultrapassar limites efetivos.

A verificação de aceitação deverá utilizar
os valores inteiros reais.

Não implementar rotinas periódicas pesadas para
calcular a capacidade.

Obter os totais diretamente da autoridade.

Não contar arquivos existentes no storage.

A exclusão de arquivos não restabelece capacidade
criptográfica anteriormente consumida.

## 22. Capacidade comercial futura

Registrar a política planejada:

- Alertar a administração a partir de 70%.
- Restringir novas vendas a partir de 90%.
- Preservar capacidade para compromissos assumidos.
- Bloquear reservas acima dos limites autorizados.

O limite de 90% não representa garantia automática
de capacidade para atender todos os depósitos pagos.

A futura autorização comercial deverá considerar
o orçamento necessário para depósitos pendentes,
mensagens e novas tentativas.

Não implementar neste RF:

- Reserva comercial de capacidade.
- Integração com pagamentos.
- Suspensão automática de vendas.
- Compromissos financeiros.
- Alterações nos estados de publicação.

Manter:

commercially_available: false

Registrar a dependência dessa política no
desenvolvimento futuro dos pagamentos e da selagem.

## 23. Consulta administrativa

Implementar uma operação administrativa:

GET /api/v1/admin/capsules/:id/crypto/nonce-status

Criar uma permissão específica equivalente a:

capsules.crypto_nonce_status.read

Exigir:

- Sessão administrativa válida.
- MFA concluído.
- Permissão correspondente.

Não exigir nova confirmação de senha e TOTP
para uma consulta simples de capacidade.

Retornar somente informações operacionais.

Estrutura conceitual:

{
  "capsule_uuid": "UUID da cápsula",
  "status": "active",
  "policy_version": 1,
  "reserved_operations": 1000,
  "maximum_operations": 67108864,
  "consumed_blocks": 2500005000,
  "maximum_blocks": 35184372088832,
  "remaining_operations": 67107864,
  "remaining_blocks": 35181872083832,
  "capacity_level": "normal"
}

Os valores acima são ilustrativos.

Distinguir:

- Cápsula sem chave provisionada.
- Chave sem autoridade inicializada.
- Autoridade indisponível.
- Autoridade suspensa.
- Autoridade somente leitura.
- Orçamento esgotado.

Uma autoridade indisponível não deverá ser
representada por contadores iguais a zero.

Não retornar:

- Capsule Key.
- KEK.
- Identidade HMAC.
- Segredo HMAC.
- Nonce reservado.
- Endereço privado da autoridade.
- Credenciais.
- Caminhos de segredos.

Não criar operações HTTP de reserva, incremento,
reinicialização ou edição de contadores.

Não disponibilizar informações de orçamento
no catálogo público.

Preservar o OpenAPI público existente.

## 24. Segregação de permissões PostgreSQL

Criar papéis específicos para a autoridade
de nonces.

Separar minimamente:

- Autoridade estrutural de migrations.
- Papel operacional de reserva.
- Papel de consulta administrativa.

O papel de reserva deverá possuir somente
as permissões necessárias à operação atômica.

Preferir uma função PostgreSQL restrita que
centralize as regras de reserva, se compatível
com o modelo existente.

Caso sejam utilizadas funções SECURITY DEFINER:

- Definir search_path seguro.
- Qualificar objetos utilizados.
- Revogar EXECUTE de PUBLIC.
- Utilizar proprietário estrutural controlado.
- Não permitir SQL dinâmico desnecessário.

Não permitir UPDATE arbitrário dos contadores
por papéis operacionais.

Não permitir:

- Redução dos totais.
- DELETE.
- TRUNCATE.
- Alteração da identidade efetiva.
- Alteração da política.
- Reinicialização da sequência.
- Alteração arbitrária do estado de escrita.

O papel de consulta deverá acessar exclusivamente
os metadados necessários à administração.

A API pública, os workers genéricos de mídia
e o provisionamento de identidades administrativas
não deverão possuir credenciais de reserva.

O futuro processo criptográfico receberá acesso
específico no RF022.

Não montar KEK ou Capsule Keys no PostgreSQL
de nonces.

Validar os privilégios com conexões reais
dos papéis implementados.

## 25. Auditoria e observabilidade

Registrar eventos relevantes:

- Inicialização autorizada.
- Mudança de estado.
- Indisponibilidade da autoridade.
- Violação dos limites.
- Falha de continuidade.
- Tentativa de alteração indevida.
- Aproximação dos níveis de capacidade.

Não registrar individualmente milhões de
reservas em auditoria administrativa apenas
para reproduzir os contadores existentes.

Utilizar métricas e registros agregados quando
suficientes para operação e diagnóstico.

Não registrar:

- MASTER.
- Capsule Key.
- KEK.
- Identidade HMAC.
- Segredo de identidade.
- Conteúdo de vídeos.
- Conteúdo de mensagens.
- Credenciais da autoridade.

O nonce não é material secreto, mas não deverá
ser exposto desnecessariamente nos logs.

Registrar eventos de transição de capacidade
sem emitir alertas redundantes para cada reserva.

Não implementar novo serviço de observabilidade.

Reutilizar os mecanismos existentes.

## 26. Dimensionamento

Documentar os seguintes cenários de referência.

### 26.1. Cinco milhões de depósitos

Considerando:

- 5.000.000 vídeos.
- 5.000.000 mensagens.
- Vídeos de 40.000.000 bytes.

Resultado mínimo:

- 10.000.000 reservas.
- 200 TB decimais de vídeos.
- 12.500.025.000.000 blocos para os vídeos.
- 400 TB de vídeos considerando duas cópias.

Os valores não incluem conteúdo das mensagens,
tentativas adicionais ou sobrecargas de armazenamento.

### 26.2. Dez milhões de depósitos

Considerando:

- 10.000.000 vídeos.
- 10.000.000 mensagens.
- Vídeos de 40.000.000 bytes.

Resultado mínimo:

- 20.000.000 reservas.
- 400 TB decimais de vídeos.
- 25.000.050.000.000 blocos para os vídeos.
- 800 TB de vídeos considerando duas cópias.

Não transformar esses cenários em capacidade
comercial garantida.

A quantidade admissível depende dos tamanhos
efetivos, das falhas e das demais operações.

## 27. Limites e homologação criptográfica

Registrar expressamente que:

- Nonces de 96 bits não garantem utilização
  ilimitada de uma Capsule Key.
- A segurança do AES-GCM depende também do
  volume acumulado e das tentativas de autenticação.
- Os limites de 2^26 reservas e 2^45 blocos
  permanecem candidatos de dimensionamento.
- A análise de risco agregado ainda é necessária.
- O modelo de uma única chave por cápsula
  permanece inalterado.

Manter vinculadas à PD-09:

- Validação do limite acumulado definitivo.
- Limites de verificações criptográficas inválidas.
- Risco agregado entre múltiplas cápsulas.
- Duração operacional da chave.
- Política definitiva de esgotamento.
- Homologação da autoridade de nonces.
- Fencing efetivo.
- Recuperação após perda física da autoridade.

Não habilitar os novos limites automaticamente
em STAGING ou PROD.

A validação dos contadores em DEV não representa
uma certificação criptográfica para produção.

## 28. Testes obrigatórios

Seguir a estratégia de testes do AGENTS.md.

Executar testes direcionados durante a implementação
e a regressão padrão ao concluir.

### 28.1. Representação dos nonces

Validar:

- Exatamente 12 bytes.
- Ordem big-endian.
- Preservação de zeros iniciais.
- Primeiro nonce igual a 1.
- Transições entre bytes.
- Serialização dos valores elevados.
- Rejeição de valores inválidos.
- Ausência de wraparound.

### 28.2. Orçamento criptográfico

Validar:

- Conteúdo de 1 byte.
- Conteúdo de 15 bytes.
- Conteúdo de 16 bytes.
- Conteúdo de 17 bytes.
- Vídeo de 40.000.000 bytes.
- Tamanho máximo permitido.
- Tamanho acima do máximo.
- Valores negativos.
- Valores fracionários.
- Valores inválidos.
- Cálculo de AAD e bloco de comprimentos.
- Fronteiras exatas dos limites.
- Esgotamento por reservas.
- Esgotamento por blocos.
- Ausência de débito parcial em reserva rejeitada.

### 28.3. Identidade e inicialização

Validar:

- Inicialização autorizada.
- Inicialização idempotente.
- Associação histórica divergente.
- Identidade efetiva duplicada.
- Identidade ausente.
- Chave sem custódia.
- Ambiente incompatível.
- Política incompatível.
- Ausência de inicialização automática.
- Preservação dos contadores existentes.

### 28.4. Concorrência real

Utilizar PostgreSQL real.

Executar reservas concorrentes a partir de
múltiplas conexões e processos.

Validar:

- Nenhum nonce duplicado.
- Nenhuma redução de contador.
- Totais exatos.
- Sequências independentes para chaves distintas.
- Compartilhamento da sequência entre vídeo e mensagem.
- Rejeição concorrente no limite do orçamento.

Executar um ensaio direcionado com pelo menos
10.000 reservas sintéticas distribuídas entre
múltiplos processos.

Utilizar os recursos disponíveis sem transformar
o ensaio em benchmark extensivo.

Não exigir a criação de milhões de arquivos
ou centenas de TB de conteúdo.

Os cenários de milhões de reservas poderão
ser avaliados por testes de fronteira e cálculos
inteiros sobre estados sintéticos controlados.

Registrar testes de carga extensivos para o
marco próprio de homologação.

### 28.5. Falhas e durabilidade

Validar:

- Falha antes do commit.
- Commit confirmado.
- Perda da resposta após commit.
- Cancelamento após reserva.
- Encerramento abrupto do processo.
- Reinício da autoridade.
- Indisponibilidade temporária.
- Nova tentativa após falha.
- Preservação dos totais.
- Ausência de reaproveitamento de nonce.

Não simular confirmação de commit quando
a transação estiver incerta.

### 28.6. Recuperação e retrocesso

Executar ensaios controlados em ambiente descartável.

Cenário A:

1. Inicializar autoridade sintética.
2. Realizar reservas.
3. Criar backup do banco principal.
4. Realizar reservas adicionais.
5. Restaurar somente o banco principal.
6. Reconciliar as associações históricas.
7. Confirmar preservação dos totais da autoridade.
8. Reservar um novo nonce superior aos anteriores.

Cenário B:

1. Criar estado sintético da autoridade.
2. Realizar reservas adicionais.
3. Simular perda da continuidade autorizada.
4. Colocar a autoridade em estado bloqueado.
5. Confirmar rejeição de novas reservas.

Cenário C:

1. Tornar a autoridade indisponível.
2. Solicitar novas reservas.
3. Confirmar falha segura.
4. Restabelecer a autoridade original.
5. Validar sua continuidade.
6. Confirmar preservação dos contadores.

Cenário D:

1. Criar uma cópia descartável da autoridade.
2. Simular manutenção ou restauração.
3. Confirmar que o procedimento não promove
   automaticamente essa cópia como autoridade válida.
4. Verificar as restrições operacionais previstas.

Não declarar detecção automática de rollback
se o ensaio depender de uma ação explícita
do procedimento de manutenção.

Não declarar fencing completo de workers
criptográficos ainda não implementados.

### 28.7. Segurança e permissões

Validar utilizando os papéis PostgreSQL reais:

- Reserva autorizada.
- Consulta administrativa autorizada.
- Tentativa de redução dos contadores.
- Tentativa de alteração direta.
- Exclusão.
- Truncamento.
- Alteração da identidade.
- Alteração arbitrária da política.
- Acesso pelos papéis não autorizados.
- Ausência de KEK e Capsule Keys na autoridade.

### 28.8. Consulta administrativa

Validar:

- Sessão válida.
- MFA.
- Permissão.
- Ausência de autorização.
- Cápsula inexistente.
- Cápsula sem chave.
- Autoridade não inicializada.
- Autoridade indisponível.
- Estado suspenso.
- Estado somente leitura.
- Capacidade normal.
- Alerta de capacidade.
- Capacidade crítica.
- Esgotamento.
- Ausência de material criptográfico secreto.

### 28.9. Preservação dos contratos existentes

Executar os testes pertinentes aos contratos:

- RF019.
- RF020.
- Representação dos nonces no envelope v1.

Preservar os vetores criptográficos anteriores.

Não modificar os resultados esperados para
acomodar a nova implementação.

Não alterar o Capsule Key Manager.

### 28.10. Qualidade

Ao concluir:

- Executar a regressão padrão do RSpec.
- Executar RuboCop.
- Executar Brakeman.
- Validar OpenAPI administrativo.
- Confirmar preservação do OpenAPI público.
- Validar a configuração Docker Compose.

Reutilizar imagens e ambientes existentes.

Não reconstruir FFmpeg, FFprobe ou ImageMagick
sem necessidade direta.

Não executar suítes especializadas de S3,
pagamentos ou processamento de mídia sem
impacto identificado.

## 29. Documentação de recuperação operacional

Criar ou atualizar um guia operacional contendo:

- Inicialização da autoridade.
- Configuração dos bancos.
- Configuração das credenciais.
- Procedimento de suspensão.
- Procedimento de manutenção.
- Backup da autoridade.
- Restauração do banco principal.
- Tratamento de autoridade indisponível.
- Tratamento de perda da continuidade.
- Critérios de bloqueio permanente de escrita.
- Exclusão de processos obsoletos.
- Restrições de clonagem.
- Limites da proteção implementada.

Destacar que um backup antigo da autoridade
não é suficiente para autorizar novas cifras.

Não implementar o DR Kit completo neste requisito.

Manter vínculo com a PD-21 e com a RT016.

Não declarar a recuperação integral homologada.

## 30. Pendências técnicas

Preservar:

- RT040: processamento de vídeos no dispositivo.
- RT041: auditoria abrangente.
- RT042: confirmação independente da Capsule Key.

Registrar, utilizando os próximos identificadores
disponíveis ou pendências existentes compatíveis:

1. Homologação do orçamento criptográfico definitivo.
2. Durabilidade física e fencing da autoridade.
3. Recuperação da autoridade após desastre.
4. Integração do orçamento com compromissos comerciais.
5. Testes extensivos de concorrência e capacidade.

Evitar duplicar pendências já existentes.

Classificar como bloqueantes para produção
os requisitos de segurança ainda não homologados.

## 31. Fora do escopo

Não implementar:

- Alterações no Capsule Key Manager.
- Geração da MASTER.
- Derivação de Capsule Keys.
- Alterações na receita HKDF.
- Alterações no AES-256-KWP.
- Rotação de KEK.
- Rotação de Capsule Keys.
- Rotação do segredo de identidade.
- Confirmação independente da origem da Capsule Key.
- Criptografia operacional AES-GCM.
- Descriptografia operacional.
- Criptografia de vídeos.
- Criptografia de mensagens.
- Replicação de memórias.
- Pagamentos.
- Reserva comercial de capacidade.
- Interface gráfica administrativa.
- Failover automático.
- Redis.
- Microsserviços.
- Infraestrutura definitiva de produção.
- Auditoria abrangente da aplicação.
- DR Kit completo.

## 32. Documentação

Atualizar os documentos efetivamente afetados:

- NONCE_MANAGEMENT.md.
- CRYPTOGRAPHIC_CONTRACT.md.
- CAPSULE_API_INTEGRATION.md.
- CAPSULE_KEY_CUSTODY.md, quando necessário.
- SECURITY.md.
- ARCHITECTURE.md.
- Documentação dos bancos de dados.
- Documentação de permissões PostgreSQL.
- OpenAPI administrativo.
- Guia operacional de nonces.
- Histórico de decisões arquiteturais.
- Registro de pendências técnicas.
- Changelog.
- Versão da aplicação.

Criar uma ADR específica para registrar a
autoridade independente de nonces.

Utilizar o próximo identificador ADR disponível.

Documentar a decisão de não utilizar Redis
ou um microsserviço independente.

Preservar os formatos criptográficos existentes.

Não declarar PD-08, PD-09 ou PD-21 integralmente
resolvidas.

Não registrar funcionalidades futuras como
implementadas.

## 33. Critérios de aceitação

O RF021 será considerado concluído em DEV quando:

- A autoridade independente estiver implementada.
- A identidade efetiva da chave for preservada.
- A sequência produzir nonces de 96 bits.
- Nenhuma reserva confirmada puder ser reutilizada.
- Os contadores forem monotônicos.
- As reservas forem atômicas.
- O orçamento for debitado antes da futura cifra.
- Vídeos e mensagens compartilharem a sequência.
- A concorrência real estiver validada.
- O esgotamento produzir bloqueio seguro.
- Falhas não permitirem reutilização.
- A restauração isolada do banco principal não
  retroceder os contadores da autoridade.
- O procedimento bloquear novas reservas quando
  a continuidade histórica estiver incerta.
- As permissões estiverem segregadas.
- A administração puder consultar a capacidade.
- Nenhum material secreto for exposto.
- A disponibilidade comercial permanecer desabilitada.
- Os testes aplicáveis estiverem aprovados.
- A documentação estiver atualizada.

A aceitação em DEV não representa homologação
do orçamento criptográfico para produção.

A proteção física contra perda da autoridade,
split-brain e escritores obsoletos deverá ser
homologada antes de criptografar memórias reais.

## 34. Relatório final

Apresentar:

- Resumo da implementação.
- Arquivos criados e modificados.
- Arquitetura da autoridade de nonces.
- Configuração dos dois bancos.
- Migrations implementadas.
- Estrutura e constraints.
- Modelo de permissões PostgreSQL.
- Serviço interno de reserva.
- Política de orçamento implementada.
- Endpoint administrativo.
- Resultado dos testes de concorrência.
- Quantidade de reservas efetivamente executadas.
- Evidências de unicidade.
- Evidências dos testes de falha.
- Evidências dos testes de recuperação.
- Limitações do mecanismo de fencing.
- Resultado dos testes de segurança.
- Resultado da regressão.
- Resultado do RuboCop e Brakeman.
- Pendências e riscos identificados.
- Documentação atualizada.
- Versão final da aplicação.
- Versão final do OpenAPI administrativo.

Distinguir claramente:

- Funcionalidades implementadas.
- Testes efetivamente executados.
- Comportamentos simulados.
- Limites ainda não homologados.
- Funcionalidades futuras.

Não implementar requisitos posteriores.