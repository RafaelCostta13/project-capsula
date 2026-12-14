# RF022 — Criptografia de Vídeos e Mensagens

## 1. Identificação

- Projeto: Capsule API.
- Requisito: RF022.
- Versão da aplicação: 0.22.0.
- Dependências: RF019, RF020 e RF021 concluídos.
- Ambientes de implementação: DEV e TEST.

## 2. Objetivo

Implementar o núcleo operacional responsável pela
criptografia autenticada dos vídeos e mensagens
pertencentes às cápsulas.

Integrar:

- Parâmetros criptográficos do RF019.
- Custódia das Capsule Keys do RF020.
- Autoridade de nonces do RF021.
- AES-256-GCM.
- Envelope criptográfico v1.
- SHA-256 do envelope completo.

Utilizar uma única Capsule Key por cápsula, preservando
a estratégia criptográfica definida pelo projeto.

A implementação deverá permitir produzir envelopes
criptográficos válidos, verificáveis e compatíveis com
o Capsule Key Manager.

Neste requisito, executar criptografias exclusivamente
com material sintético e em jornadas controladas.

Não habilitar a criptografia comercial de depósitos.

O armazenamento definitivo e redundante dos envelopes
será implementado no RF023.

## 3. Documentação de referência

Consultar AGENTS.md, as skills aplicáveis e as versões
mais recentes dos documentos:

- CRYPTOGRAPHIC_CONTRACT.md
- ENCRYPTION_FORMAT.md
- KEY_DERIVATION.md
- CAPSULE_KEY_CUSTODY.md
- NONCE_MANAGEMENT.md
- CAPSULE_API_INTEGRATION.md
- KEY_RECOVERY.md
- VERSIONING.md
- PYTHON_RUBY_INTEROPERABILITY.md
- CRYPTO_VALIDATION.md
- TEST_VECTORS.md
- SECURITY.md

Consultar também as implementações efetivas dos RFs
019, 020 e 021.

Verificar a conclusão do RF021 antes de integrar sua
autoridade de nonces.

Caso alguma dependência esteja incompleta ou apresente
divergência relevante, registrar o bloqueio.

Não substituir a autoridade real por uma implementação
temporária e declarar a integração concluída.

## 4. Modelo criptográfico

Preservar integralmente:

- Capsule Key: 32 bytes.
- Algoritmo: AES-256-GCM.
- Nonce: 12 bytes.
- Tag de autenticação: 16 bytes.
- AAD: 55 bytes.
- Digest externo: SHA-256 de 32 bytes.
- Envelope version: 1.
- Crypto version: 1.
- Key generation: 1.

Cada vídeo será criptografado em uma operação
AES-GCM independente.

Cada mensagem será criptografada em outra operação
AES-GCM independente.

Vídeos e mensagens utilizarão a mesma Capsule Key
da respectiva cápsula, com nonces distintos.

Não introduzir:

- Chaves individuais por vídeo.
- Chaves individuais por mensagem.
- Chaves individuais por depósito.
- Derivação adicional por usuário.
- Algoritmos criptográficos próprios.
- Divisão do arquivo em envelopes independentes
  sem evolução aprovada do contrato.

A MASTER permanecerá exclusivamente offline.

A KEK será utilizada apenas para recuperação interna
das Capsule Keys encapsuladas.

## 5. Fronteira de execução criptográfica

Criar um perfil interno específico para execução das
operações criptográficas autorizadas, utilizando
a mesma aplicação Rails.

Denominação sugerida:

worker-crypto

Reutilizar a infraestrutura existente de execução,
segregação de processos e custódia.

O perfil criptográfico deverá possuir somente:

- Acesso aos parâmetros históricos necessários.
- Acesso aos registros operacionais de custódia.
- Acesso autorizado à KEK e ao segredo de identidade.
- Acesso restrito à autoridade de nonces.
- Acesso aos objetos temporários elegíveis, quando
  necessário à jornada de integração.

Não disponibilizar esses acessos à API pública,
à administração convencional ou aos workers de mídia.

Não introduzir um microsserviço HTTP de criptografia.

Não disponibilizar um endpoint que aceite conteúdos
arbitrários e devolva envelopes criptográficos.

Não iniciar consumo automático de depósitos reais.

O perfil deverá permitir jornadas sintéticas
controladas em DEV e TEST.

A integração definitiva com o ciclo operacional dos
depósitos ocorrerá nos requisitos posteriores.

## 6. Serviço interno de criptografia

Implementar um serviço interno equivalente a:

CapsuleCryptography::EnvelopeEncryption

Adequar a nomenclatura ao padrão existente.

O serviço deverá receber:

- Referência autorizada da cápsula.
- Referência do depósito.
- Identificador permanente do objeto.
- Finalidade do objeto.
- Fonte de leitura do plaintext.
- Tamanho exato do plaintext.
- Referência confiável de integridade da origem,
  quando aplicável.

O chamador não deverá fornecer arbitrariamente:

- Capsule Key em texto puro.
- KEK.
- Nonce.
- Crypto version.
- Key generation.
- AAD construído externamente.

Esses dados deverão ser obtidos ou construídos
internamente a partir dos contratos autorizados.

O serviço deverá produzir:

- Envelope criptográfico completo.
- SHA-256 do envelope.
- Tamanho do envelope.
- Identidade do objeto.
- Versões criptográficas utilizadas.

Não retornar a Capsule Key ao chamador.

O resultado deverá possuir um ciclo de vida explícito
para utilização e descarte do artefato temporário.

## 7. Identidade criptográfica do objeto

Cada objeto criptografado deverá possuir:

- UUID permanente da cápsula.
- UUID permanente do depósito.
- UUID permanente do objeto.
- Finalidade criptográfica.

Utilizar UUID v4 em representação binária de 16 bytes,
na ordem de rede.

Finalidades:

- 0x01: vídeo.
- 0x02: mensagem.

A identidade do objeto representa uma revisão
imutável do conteúdo.

Para vídeos, reutilizar a identidade permanente da
versão aprovada implementada nos requisitos anteriores,
caso seja compatível com o contrato criptográfico.

Não utilizar o identificador de um job como identidade
permanente do conteúdo.

Caso o modelo existente não possua uma identidade
adequada para determinada finalidade, definir o
mecanismo mínimo necessário e documentá-lo.

Uma substituição de conteúdo deverá produzir outra
identidade de objeto.

Uma nova tentativa de cifrar exatamente a mesma revisão
poderá preservar sua identidade, mas deverá utilizar
outro nonce.

A publicação de uma tentativa não poderá sobrescrever
indiscriminadamente um resultado anterior.

O controle definitivo de publicação e reconciliação
dos envelopes será implementado no RF023.

## 8. Seleção do vídeo

Preservar a identidade e a aprovação estabelecidas
no RF018.

A criptografia deverá utilizar exatamente:

- O vídeo original aprovado, quando compatível; ou
- O resultado processado aprovado.

Não selecionar automaticamente o último vídeo
disponível sem verificar a aprovação correspondente.

Verificar:

- Titularidade e associação do depósito.
- Identidade da revisão aprovada.
- Identidade da origem.
- Tamanho esperado.
- SHA-256 esperado.
- Elegibilidade operacional.
- Ausência de substituição da revisão selecionada.

Não realizar nova compressão, remux ou transcodificação.

A criptografia deverá preservar integralmente os
bytes do vídeo aprovado.

Utilizar os mecanismos de leitura restrita existentes
para acessar a origem no Object Storage.

Não conceder acesso irrestrito aos storages.

Neste RF, realizar a integração com vídeos aprovados
exclusivamente em jornadas sintéticas controladas.

Não iniciar automaticamente a criptografia como
consequência de uma aprovação do RF018.

A aprovação do titular não equivale à autorização
comercial para selagem do depósito.

## 9. Mensagens privadas

O núcleo criptográfico deverá aceitar mensagens como
sequências de bytes.

Para mensagens textuais, utilizar UTF-8 válido,
preservando integralmente os bytes fornecidos pela
camada de negócio.

Não aplicar durante a criptografia:

- Trim.
- Normalização Unicode.
- Alteração de quebras de linha.
- Conversão de caracteres.
- Compressão.
- Transformação de HTML.
- Conversão automática de formato.

A validação comercial do conteúdo da mensagem deverá
ocorrer antes da sua criptografia.

Caso a funcionalidade de cadastro de mensagens privadas
ainda não exista, utilizar entradas sintéticas para
validar o núcleo criptográfico.

Não criar endpoints públicos ou tabelas comerciais
de mensagens apenas para viabilizar este RF.

Não criptografar o título público do depósito.

O título e a mensagem privada possuem finalidades
distintas no modelo de negócio.

Documentar a futura integração da mensagem privada
ao fluxo de selagem.

## 10. Recuperação da Capsule Key

Utilizar exclusivamente o mecanismo de recuperação
interna implementado no RF020.

O serviço deverá:

1. Localizar os parâmetros históricos da cápsula.
2. Localizar o registro operacional correspondente.
3. Recuperar a Capsule Key mediante AES-256-KWP.
4. Validar a associação histórica encapsulada.
5. Validar a identidade efetiva da chave.
6. Verificar a elegibilidade da operação.
7. Disponibilizar a chave somente dentro da fronteira
   criptográfica autorizada.

Não derivar Capsule Keys a partir da MASTER na API.

Não armazenar a chave recuperada em:

- Banco de dados.
- Arquivos temporários.
- Cache.
- Jobs.
- Sessões.
- Variáveis de ambiente.
- Logs.

Evitar manter a chave recuperada em memória além
do necessário à operação.

Não prometer apagamento integral das cópias mantidas
internamente por Ruby ou OpenSSL.

## 11. Confirmação da chave e bloqueios operacionais

Preservar a RT042.

O estado provisioned_unconfirmed não comprova que
a Capsule Key foi derivada da MASTER correta.

Não alterar esse estado mediante:

- Sucesso do AES-KWP.
- Sucesso de uma criptografia AES-GCM.
- Sucesso de round-trip com a própria chave.
- Sucesso de uma reserva de nonce.
- Declaração administrativa simples.

Permitir operações sintéticas de validação somente
em ambiente DEV ou TEST e por execução controlada.

Não criar um parâmetro HTTP que ignore a confirmação
da chave.

Não criar uma configuração genérica que permita
criptografar depósitos reais com chaves não confirmadas.

O mecanismo de validação sintética deverá ser
inacessível aos fluxos comerciais da aplicação.

Antes de qualquer criptografia real, exigir:

- Confirmação independente da Capsule Key.
- Autoridade de nonces homologada.
- Orçamento criptográfico aprovado.
- Condições comerciais e de segurança correspondentes.

Não resolver artificialmente a RT042 neste RF.

## 12. Preparação do plaintext

Verificar o tamanho exato do conteúdo antes de
solicitar a reserva criptográfica.

A preparação deverá produzir uma fonte de leitura
estável para a tentativa.

Para vídeos:

- Utilizar leitura incremental.
- Conferir o tamanho efetivamente recebido.
- Calcular SHA-256 da origem.
- Comparar com o digest confiável do vídeo aprovado.

A verificação da origem deverá ser concluída antes
de disponibilizar o envelope como resultado válido.

Preferir validar a origem antes da reserva quando
isso puder ser realizado sem comprometer a identidade
dos bytes efetivamente cifrados.

Caso a validação exija materialização temporária,
utilizar arquivo privado, limitado e de ciclo de vida
controlado, conforme a infraestrutura existente.

Não aceitar uma verificação de hash realizada sobre
um arquivo diferente daquele utilizado na cifra.

Evitar condições de troca entre verificação e uso.

Caso uma divergência seja detectada após a reserva,
abortar a operação e manter o nonce e o orçamento
consumidos.

Não carregar integralmente vídeos na memória.

Não duplicar arquivos temporários sem necessidade.

## 13. Reserva de nonce

Utilizar exclusivamente a autoridade implementada
no RF021.

A reserva deverá considerar:

- Identidade efetiva da Capsule Key.
- Associação histórica.
- Finalidade do objeto.
- Tamanho exato do plaintext.
- Política criptográfica vigente.

O serviço deverá obter a confirmação durável
da reserva antes de iniciar o AES-GCM.

Não iniciar a cifra:

- Se a autoridade estiver indisponível.
- Se a associação histórica divergir.
- Se a autoridade estiver suspensa.
- Se o estado estiver somente leitura.
- Se o orçamento estiver esgotado.
- Se o commit da reserva estiver incerto.
- Se houver dúvida sobre a continuidade da sequência.

Não utilizar um gerador aleatório como fallback.

Não gerar nonce localmente.

Não reutilizar nonce encontrado em arquivo existente.

Não permitir que uma reserva seja entregue a mais
de uma tentativa criptográfica.

Não persistir a reserva como um item reentregável
de fila.

Uma reserva deverá ser utilizada imediatamente
pela tentativa autorizada ou descartada.

## 14. Exclusão de escritores obsoletos

Integrar a operação de cifra às condições de execução
autorizadas definidas no RF021.

Antes de iniciar a operação AES-GCM, verificar
a autorização operacional correspondente.

Preservar o modelo de autoridade única.

Em manutenção, restauração ou perda de continuidade:

- Suspender novas reservas.
- Interromper processos criptográficos antigos.
- Descartar reservas mantidas em memória.
- Impedir a promoção automática de outra autoridade.

Uma simples verificação realizada antes da cifra
não constitui fencing completo contra processos
obsoletos.

Não declarar resolvido o fencing de produção
apenas por validar um identificador de autoridade.

Enquanto não existir garantia homologada contra
escritores obsoletos, manter a criptografia restrita
a material sintético.

Registrar os controles efetivamente implementados
e as limitações remanescentes.

## 15. Formato do envelope criptográfico v1

Implementar exatamente o formato definido em
ENCRYPTION_FORMAT.md.

Não modificar offsets, versões, tamanhos ou
representações binárias.

Estrutura:

| Offset | Tamanho | Campo |
| --- | --- | --- |
| 0 | 1 byte | envelope_version |
| 1 | 1 byte | crypto_version |
| 2 | 4 bytes | key_generation |
| 6 | 16 bytes | capsule_uuid |
| 22 | 16 bytes | deposit_uuid |
| 38 | 16 bytes | object_uuid |
| 54 | 1 byte | purpose |
| 55 | 12 bytes | nonce |
| 67 | N bytes | ciphertext |
| 67 + N | 16 bytes | authentication_tag |

Valores iniciais:

- Envelope version: 0x01.
- Crypto version: 0x01.
- Key generation: 0x00000001.
- Purpose vídeo: 0x01.
- Purpose mensagem: 0x02.

Utilizar unsigned big-endian para key_generation.

O cabeçalho deverá possuir exatamente 55 bytes.

O AAD será exatamente esse cabeçalho.

Não adicionar:

- Separadores.
- JSON.
- Padding adicional.
- Campos de tamanho.
- Identificadores textuais.
- Master ID.
- KEK ID.
- Salt.
- Digest SHA-256.
- Metadados comerciais.

O nonce deverá ocupar exatamente 12 bytes.

O ciphertext deverá possuir o mesmo tamanho
do plaintext.

A tag deverá possuir exatamente 16 bytes.

O tamanho total será:

envelope_size = plaintext_size + 83

O envelope deverá conter um único objeto completo.

Não concatenar múltiplos envelopes.

## 16. Implementação AES-256-GCM

Utilizar Ruby/OpenSSL e o algoritmo AES-256-GCM.

Não implementar manualmente:

- AES.
- GCM.
- GHASH.
- Geração da sequência interna de blocos.
- Cálculo da tag.

Fluxo de criptografia:

1. Inicializar um novo contexto AES-256-GCM.
2. Configurar a Capsule Key.
3. Configurar o nonce reservado.
4. Configurar o AAD de exatamente 55 bytes.
5. Processar o plaintext incrementalmente.
6. Finalizar a operação.
7. Obter a tag integral de 16 bytes.
8. Finalizar a construção do envelope.

Nunca reutilizar uma instância de Cipher entre
objetos independentes sem reinicialização adequada.

Preferir uma instância nova por operação.

Não truncar a tag.

Não utilizar autenticação opcional.

Não utilizar AES-CBC, AES-CTR isolado ou outro
algoritmo como fallback.

A criptografia de um vídeo grande deverá ocorrer
em uma única operação lógica AES-GCM, mesmo quando
processada por múltiplas chamadas de update.

O tamanho dos buffers não altera a quantidade
de nonces utilizados.

## 17. Processamento incremental e recursos

Utilizar buffers limitados para leitura,
criptografia, escrita e cálculo de digest.

Reutilizar o padrão de streaming existente
no projeto.

Adotar inicialmente um buffer de referência
de 64 KiB, ajustável internamente caso exista
justificativa técnica.

Não utilizar:

- File.binread para vídeos completos.
- Concatenação acumulativa de todo o ciphertext.
- Base64 do arquivo criptografado.
- Serialização JSON do conteúdo do vídeo.
- Carregamento integral do vídeo em Active Record.

Manter o consumo de memória independente,
na medida do possível, do tamanho do conteúdo.

O tamanho máximo criptográfico por objeto seguirá
a política efetivamente implementada no RF021.

Não confundir esse limite com o tamanho comercial
dos vídeos.

Preservar os limites de vídeo definidos pelo
fluxo RF015–RF018.

Implementar tratamento seguro para:

- Falta de espaço temporário.
- Erro de leitura.
- Erro de escrita.
- Conteúdo truncado.
- Conteúdo acima do tamanho autorizado.
- Encerramento ou cancelamento da tentativa.

Não estabelecer novos limites de infraestrutura
de produção sem homologação.

## 18. SHA-256 do envelope

Calcular SHA-256 incrementalmente sobre todos
os bytes produzidos.

O digest deverá cobrir:

- Cabeçalho completo.
- Nonce.
- Ciphertext completo.
- Tag integral.

Não incluir o próprio digest em seu cálculo.

Não calcular somente o hash do ciphertext.

Não utilizar o ETag do Object Storage como
substituto do SHA-256.

O resultado deverá disponibilizar:

- Digest binário de 32 bytes.
- Representação hexadecimal minúscula de 64
  caracteres, quando necessária.

O digest deverá permanecer separado do envelope.

A futura persistência do digest confiável será
responsabilidade do catálogo de objetos do RF023.

O SHA-256 detecta corrupção e divergência de bytes.

Não considerar o SHA-256 isoladamente uma prova
de autenticidade contra um invasor capaz de alterar
simultaneamente o envelope e seu digest.

A autenticação criptográfica continuará sendo
responsabilidade do AES-GCM.

## 19. Artefatos temporários

O RF022 deverá produzir um envelope completo
utilizável pela futura camada de armazenamento.

Não realizar publicação definitiva nos storages
primário e secundário neste requisito.

Quando necessário, utilizar um arquivo temporário
privado de ciphertext.

Requisitos:

- Permissões restritas.
- Nome gerado internamente.
- Ausência de conteúdo secreto no nome.
- Limites de tamanho.
- Ciclo de vida explícito.
- Descarte em caso de falha.
- Descarte após encerramento do teste ou consumo
  controlado do resultado.

Não considerar arquivos temporários como armazenamento
definitivo de memórias.

Não marcar o depósito como selado com base na
existência de um arquivo temporário.

Não remover o vídeo original ou aprovado em razão
do sucesso da criptografia neste RF.

A limpeza de artefatos órfãos após encerramentos
abruptos deverá seguir os mecanismos existentes
ou permanecer registrada para integração futura.

Não declarar garantido o apagamento físico de
arquivos em SSDs ou sistemas de arquivos modernos.

## 20. Contrato de falhas e novas tentativas

Uma tentativa deverá produzir um envelope válido
e completo ou falhar sem disponibilizar resultado.

Em caso de falha após a reserva:

- Consumir definitivamente o nonce.
- Manter o orçamento debitado.
- Descartar o envelope parcial.
- Não alterar o estado comercial do depósito.
- Preservar o conteúdo original.

Caso seja necessária nova operação AES-GCM,
solicitar outro nonce.

Não reutilizar o contexto criptográfico anterior.

Não recuperar um nonce de um envelope parcial
para continuar uma tentativa interrompida.

Quando um envelope completo já existir, a futura
camada de armazenamento poderá repetir a transferência
dos mesmos bytes sem nova cifra.

A reconciliação de gravações de resultado incerto
será implementada no RF023.

Não implementar retries automáticos ilimitados.

Não realizar novas tentativas de cifra apenas
porque houve falha de transferência de um envelope
já concluído.

## 21. Validação interna do envelope

Implementar os mecanismos internos necessários
para verificar o formato e a autenticidade
dos envelopes produzidos.

Utilizar a referência esperada do objeto,
obtida independentemente do envelope recebido.

Validar:

- Tamanho mínimo de 83 bytes.
- Tamanho máximo autorizado.
- Envelope version.
- Crypto version.
- Key generation.
- UUID da cápsula.
- UUID do depósito.
- UUID do objeto.
- Finalidade.
- Comprimento do nonce.
- Comprimento da tag.
- Digest SHA-256 esperado.

Reconstruir o AAD esperado a partir dos metadados
confiáveis do objeto.

Comparar o cabeçalho recebido com o esperado.

Não confiar exclusivamente nas identidades
contidas no próprio envelope.

Uma troca entre dois envelopes igualmente válidos
deverá ser rejeitada quando a identidade esperada
for diferente.

Não selecionar automaticamente outra Capsule Key
com base apenas nos dados do envelope recebido.

## 22. Autenticação criptográfica interna

Implementar um verificador interno AES-GCM
para testes, interoperabilidade e validação
controlada de envelopes.

Não implementar endpoints de recuperação
de memórias neste RF.

O verificador deverá utilizar:

- Capsule Key histórica correta.
- AAD esperado.
- Nonce presente no envelope.
- Ciphertext.
- Tag integral.

Nenhum byte de plaintext poderá ser disponibilizado
antes da conclusão bem-sucedida da autenticação.

A saída intermediária de Cipher#update não
representa conteúdo autenticado.

Para verificações incrementais de objetos grandes,
o verificador poderá descartar imediatamente os
bytes intermediários, sem retornar ou persistir
o plaintext.

Não disponibilizar prévias de conteúdo.

Não gravar plaintext temporário produzido por
uma operação de descriptografia ainda não autenticada.

Para testes sintéticos que precisem comparar os
bytes recuperados, utilizar conteúdo limitado e
retenção privada até a autenticação bem-sucedida.

A descriptografia operacional de memórias e sua
estratégia de entrega serão tratadas posteriormente.

Não realizar uma segunda criptografia ou uma
descriptografia integral automática de cada vídeo
apenas por conveniência de implementação.

As verificações completas poderão ser executadas
nos testes direcionados e nos futuros procedimentos
de integridade e recuperação.

## 23. Interoperabilidade criptográfica

Preservar os vetores oficiais existentes,
especialmente:

- rf002-v1.json.
- rf010-interop-v1.json.
- Demais fixtures aplicáveis ao envelope v1.

Não modificar seus valores esperados.

Validar que a implementação Ruby produz exatamente
o envelope esperado quando utilizadas as entradas
sintéticas dos vetores oficiais.

Caso seja necessário utilizar nonces fixos para
reproduzir vetores:

- Restringir esse mecanismo aos testes de baixo nível.
- Utilizar somente chaves e dados sintéticos.
- Não disponibilizar essa possibilidade no serviço
  operacional de criptografia.

Executar validação independente utilizando o
Capsule Key Manager ou sua implementação criptográfica
de referência.

Validar:

1. Envelope produzido em Ruby e autenticado em Python.
2. Envelope produzido em Python e autenticado em Ruby.
3. Igualdade dos bytes do envelope para entradas iguais.
4. Igualdade do SHA-256.
5. AAD de exatamente 55 bytes.
6. Preservação dos zeros iniciais do nonce.
7. Compatibilidade da tag de 16 bytes.
8. Compatibilidade dos UUIDs binários.

Não adicionar Python como dependência de runtime.

Não exigir modificações no Capsule Key Manager.

Caso o software oficial não esteja disponível,
registrar a limitação da homologação integrada.

## 24. Segregação de permissões

Preservar os papéis implementados nos RFs anteriores.

Conceder ao perfil criptográfico apenas os acessos
estritamente necessários para:

- Leitura dos parâmetros históricos.
- Recuperação das Capsule Keys encapsuladas.
- Verificação do estado da custódia.
- Reserva autorizada de nonces.
- Leitura dos objetos temporários elegíveis.

Não conceder permissões genéricas de administração.

Não conceder UPDATE ou DELETE das chaves
operacionais.

Não conceder alteração direta dos contadores
da autoridade de nonces.

Não conceder acesso de escrita aos dados comerciais
dos usuários sem necessidade neste requisito.

A API pública e os workers de mídia não deverão
receber as credenciais criptográficas.

Utilizar os mecanismos existentes de montagem
protegida de segredos.

Validar as permissões efetivas com conexões
PostgreSQL reais.

Não testar a segregação exclusivamente com
o papel estrutural de migrations.

## 25. Auditoria e proteção de dados

Registrar eventos operacionais relevantes:

- Início autorizado da tentativa, quando necessário.
- Conclusão da criptografia.
- Falha de integridade da origem.
- Falha de custódia.
- Indisponibilidade da autoridade.
- Esgotamento de orçamento.
- Falha de escrita temporária.
- Falha de autenticação em verificação interna.

Utilizar identificadores não secretos para correlação.

Não registrar:

- MASTER.
- Capsule Key.
- KEK.
- Segredo de identidade.
- Identidade HMAC.
- Plaintext.
- Conteúdo das mensagens.
- Conteúdo dos vídeos.
- Ciphertext completo.
- Dados internos de memória.

Evitar registrar o nonce e os dados completos
do envelope sem necessidade operacional.

Não inserir dados criptográficos sensíveis em
mensagens de exceção.

Não registrar parâmetros integrais de chamadas
criptográficas em ferramentas de diagnóstico.

Não criar registros de auditoria redundantes
por bloco processado.

## 26. Integração com depósitos

Neste RF, o sucesso da criptografia não deverá
modificar o estado comercial do depósito.

Preservar:

- Aprovação existente.
- Identidade do conteúdo aprovado.
- Prazo de expiração aplicável.
- Regras de substituição de conteúdo.
- Regras de visibilidade.
- Estado comercial desabilitado.

Não alterar o depósito para:

- Paid.
- Sealed.
- Completed.
- Ready for opening.

Não realizar exclusão automática do plaintext.

Não impedir uma substituição de vídeo elegível
apenas pela existência de um ensaio criptográfico.

As operações futuras de selagem deverão vincular
transacionalmente o conteúdo aprovado à tentativa
criptográfica e à publicação do envelope.

O resultado produzido a partir de uma revisão
obsoleta não poderá ser publicado como memória
da revisão atualmente aprovada.

Registrar essa obrigação de integração para o RF023
e os requisitos futuros de pagamento e selagem.

## 27. Disponibilidade comercial

Manter:

commercially_available: false

Não disponibilizar:

- Criptografia real por solicitação pública.
- Descriptografia pública.
- Download de envelopes.
- Abertura antecipada.
- Selagem de depósitos.
- Pagamentos.
- Consulta pública de material criptográfico.

Não criar novos endpoints públicos neste RF.

Não modificar os contratos OpenAPI caso nenhuma
operação HTTP seja adicionada ou alterada.

A versão da aplicação deverá evoluir para 0.22.0.

Preservar as versões dos contratos OpenAPI efetivamente
existentes após o RF021.

## 28. Testes obrigatórios

Seguir a estratégia de testes do AGENTS.md.

Utilizar material exclusivamente sintético.

Executar testes específicos durante a implementação
e a regressão padrão ao concluir.

### 28.1. Formato binário

Validar:

- Cabeçalho de exatamente 55 bytes.
- Offsets de todos os campos.
- UUIDs binários.
- Ordem big-endian.
- Finalidades de vídeo e mensagem.
- Nonce de exatamente 12 bytes.
- Tag de exatamente 16 bytes.
- Ciphertext com tamanho igual ao plaintext.
- Envelope com tamanho plaintext + 83.
- Representação de plaintext vazio no núcleo,
  sem habilitá-lo comercialmente.
- Rejeição de versões não suportadas.
- Rejeição de identidades inválidas.
- Rejeição de envelopes truncados.

### 28.2. Criptografia e autenticação

Validar:

- Criptografia de mensagens curtas.
- Criptografia de conteúdo binário.
- Criptografia de um vídeo sintético válido.
- Conteúdo com tamanho não múltiplo de 16 bytes.
- Conteúdo processado em múltiplos buffers.
- Mesma chave e nonces distintos produzindo
  envelopes distintos.
- Preservação integral do conteúdo original.
- Chave incorreta.
- Tag incorreta.
- Nonce adulterado.
- Ciphertext adulterado.
- AAD adulterado.
- Troca de finalidade.
- Troca de depósito.
- Troca de cápsula.
- Troca de objeto.
- Ausência de liberação de plaintext não autenticado.

### 28.3. Custódia e autoridade de nonces

Validar com as implementações reais:

- Recuperação da Capsule Key.
- Identidade efetiva consistente.
- KEK incorreta.
- Custódia indisponível.
- Autoridade indisponível.
- Estado suspenso.
- Estado somente leitura.
- Orçamento esgotado.
- Reserva durável antes da cifra.
- Débito correto de blocos.
- Falha após a reserva.
- Nova tentativa com novo nonce.
- Compartilhamento da sequência entre vídeos
  e mensagens.

Não utilizar apenas mocks para comprovar a integração
entre RF020, RF021 e RF022.

### 28.4. Integridade da origem

Validar:

- Vídeo aprovado correto.
- Digest esperado divergente.
- Tamanho divergente.
- Origem truncada.
- Revisão não aprovada.
- Identidade de origem divergente.
- Preservação dos bytes do vídeo aprovado.
- Ausência de recodificação.
- Rejeição de origem modificada durante a tentativa.

### 28.5. Falhas e recursos

Validar:

- Falha durante leitura.
- Falha durante escrita.
- Falha durante finalização do AES-GCM.
- Falha antes da obtenção da tag.
- Descarte do envelope parcial.
- Preservação do nonce consumido.
- Ausência de resultado publicado.
- Preservação do vídeo original.
- Encerramento controlado da tentativa.

Realizar um ensaio de streaming com conteúdo
sintético de aproximadamente 40 MB.

Demonstrar que o serviço não depende do carregamento
integral do conteúdo na memória.

Não criar centenas de gigabytes de arquivos
para validar o dimensionamento do algoritmo.

Testes extensivos de consumo de CPU, memória,
concorrência e throughput permanecerão no marco
próprio de homologação.

### 28.6. Segregação e exposição

Validar:

- Acesso autorizado à custódia.
- Acesso autorizado à autoridade de nonces.
- Ausência de credenciais nos processos públicos.
- Ausência de acesso por workers genéricos.
- Ausência de endpoints criptográficos públicos.
- Ausência de material secreto nos logs.
- Ausência de material secreto em argumentos de jobs.
- Ausência de plaintext não autenticado em arquivos
  temporários produzidos pelo verificador.

### 28.7. Interoperabilidade

Executar os vetores oficiais aplicáveis.

Validar os envelopes produzidos por implementações
independentes em Ruby e Python.

Preservar integralmente os resultados criptográficos
esperados.

Não atualizar fixtures para acomodar diferenças
de uma implementação incompatível.

### 28.8. Jornada integrada

Executar uma jornada controlada em DEV:

1. Criar cápsula sintética.
2. Recuperar os parâmetros RF019.
3. Derivar a Capsule Key externamente.
4. Provisionar a chave pelo RF020.
5. Inicializar a autoridade do RF021.
6. Preparar vídeo sintético aprovado.
7. Preparar mensagem sintética.
8. Recuperar a Capsule Key dentro do perfil
   criptográfico autorizado.
9. Reservar nonce para o vídeo.
10. Criptografar o vídeo.
11. Reservar outro nonce para a mensagem.
12. Criptografar a mensagem.
13. Validar os dois envelopes.
14. Conferir os respectivos digests.
15. Confirmar os totais da autoridade.
16. Verificar a interoperabilidade externa.
17. Confirmar que os bytes originais foram preservados.
18. Confirmar que nenhum depósito foi selado.
19. Confirmar a indisponibilidade comercial.
20. Descartar os artefatos temporários do ensaio.

Utilizar uma mesma Capsule Key para vídeo e mensagem.

Demonstrar que os nonces são distintos.

Executar também uma tentativa controlada com falha
após a reserva e confirmar que a reserva seguinte
não reutiliza o nonce consumido.

## 29. Qualidade

Ao concluir:

- Executar a regressão padrão do RSpec.
- Executar RuboCop.
- Executar Brakeman.
- Validar os contratos OpenAPI existentes.
- Validar a configuração Docker Compose afetada.

Reutilizar imagens e dependências existentes.

Não reconstruir ferramentas de mídia sem
necessidade direta.

Não repetir o ensaio extensivo de reservas do RF021
sem alteração na autoridade de nonces.

Executar apenas os testes de integração necessários
para confirmar a utilização correta dessa autoridade.

Não executar indiscriminadamente todas as suítes
especializadas de armazenamento.

## 30. Pendências técnicas

Preservar a RT042 referente à confirmação independente
da origem da Capsule Key.

Preservar as pendências do RF021 relacionadas a:

- Homologação do orçamento criptográfico.
- Durabilidade física da autoridade.
- Recuperação de desastre.
- Fencing de processos obsoletos.
- Integração da capacidade com compromissos comerciais.

Preservar a RT041 de auditoria abrangente.

Registrar ou atualizar pendências existentes para:

- Publicação definitiva dos envelopes.
- Reconciliação de transferências incertas.
- Limpeza segura de artefatos criptográficos órfãos.
- Integração com a selagem dos depósitos.
- Descriptografia operacional autenticada.
- Testes de capacidade criptográfica.

Não duplicar registros existentes.

Classificar os bloqueios de segurança necessários
antes da utilização de memórias reais.

## 31. Fora do escopo

Não implementar:

- Alterações no Capsule Key Manager.
- Derivação de Capsule Keys na API.
- Alteração da receita HKDF.
- Alteração do formato criptográfico v1.
- Chaves individuais por vídeo ou mensagem.
- Rotação de MASTER.
- Rotação de Capsule Key.
- Rotação de KEK.
- Confirmação independente da origem da Capsule Key.
- Alteração dos limites definidos pelo RF021.
- Nova autoridade de nonces.
- Armazenamento criptografado definitivo.
- Replicação entre storages.
- Exclusão definitiva dos conteúdos originais.
- Pagamentos.
- Selagem comercial.
- Abertura de cápsulas.
- Descriptografia pública.
- Download de memórias.
- Interface gráfica.
- Processamento de vídeo no dispositivo.
- Auditoria abrangente da aplicação.
- DR Kit completo.

## 32. Documentação

Atualizar somente os documentos afetados:

- CRYPTOGRAPHIC_CONTRACT.md.
- ENCRYPTION_FORMAT.md.
- CAPSULE_API_INTEGRATION.md.
- CRYPTO_VALIDATION.md.
- PYTHON_RUBY_INTEROPERABILITY.md.
- TEST_VECTORS.md, se houver novos vetores.
- SECURITY.md.
- Documentação dos perfis de execução.
- Documentação das permissões PostgreSQL.
- Histórico de decisões arquiteturais, quando necessário.
- Registro de pendências técnicas.
- Changelog.
- Versão da aplicação.

Documentar o contrato interno de produção e entrega
do envelope para o RF023.

Registrar claramente:

- Uma Capsule Key por cápsula.
- Um nonce por operação AES-GCM.
- Débito durável antes da cifra.
- Envelope binário de plaintext + 83 bytes.
- SHA-256 do envelope completo.
- Ausência de autenticação parcial.
- Restrições de execução sintética.
- Ausência de publicação definitiva.
- Ausência de comercialização.

Não declarar funcionalidades futuras implementadas.

Não declarar PD-08, PD-09 ou PD-21 integralmente
resolvidas.

## 33. Critérios de aceitação

O RF022 será considerado concluído em DEV quando:

- O núcleo AES-256-GCM estiver implementado.
- A custódia RF020 estiver integrada.
- A autoridade RF021 estiver integrada.
- Cada tentativa reservar um nonce exclusivo.
- O orçamento for debitado antes da cifra.
- Vídeos e mensagens utilizarem a mesma Capsule Key.
- Os envelopes seguirem exatamente o formato v1.
- O SHA-256 cobrir o envelope completo.
- A origem aprovada for preservada.
- O processamento ocorrer incrementalmente.
- Envelopes adulterados forem rejeitados.
- Não houver liberação de plaintext não autenticado.
- Falhas não permitirem reutilização de nonces.
- As permissões estiverem segregadas.
- Os vetores criptográficos estiverem aprovados.
- A interoperabilidade possível estiver comprovada.
- Nenhuma memória real for criptografada.
- Nenhum depósito for selado.
- A disponibilidade comercial permanecer desabilitada.
- Os testes aplicáveis estiverem aprovados.
- A documentação estiver atualizada.

A conclusão em DEV não representa autorização para
criptografar memórias reais em produção.

## 34. Relatório final

Apresentar:

- Resumo da implementação.
- Arquivos criados e modificados.
- Serviço criptográfico implementado.
- Perfil de execução utilizado.
- Biblioteca e versões criptográficas.
- Integração com a custódia RF020.
- Integração com a autoridade RF021.
- Estrutura do envelope produzido.
- Estratégia de streaming.
- Evidências dos testes de integridade.
- Resultado dos vetores oficiais.
- Resultado da interoperabilidade Python/Ruby.
- Evidências da jornada integrada.
- Quantidade de reservas consumidas nos ensaios.
- Comportamento após falhas.
- Permissões efetivas.
- Resultado da regressão.
- Resultado do RuboCop e Brakeman.
- Pendências e limitações encontradas.
- Documentação atualizada.
- Versão final da aplicação.
- Versões dos contratos OpenAPI.

Distinguir claramente:

- Funcionalidades implementadas.
- Ensaios realizados.
- Material sintético utilizado.
- Funcionalidades futuras.
- Bloqueios para produção.

Não implementar requisitos posteriores.