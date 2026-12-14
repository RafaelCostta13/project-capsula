# Modelo de dados da Capsule API

O PostgreSQL guarda identidades, associações, metadados e estados estruturados. O armazenamento de objetos do RF003 fornece a futura persistência dos bytes fora do banco. O [schema físico](SCHEMA.md) contém as cinco tabelas de domínio do RF004, as três tabelas de autenticação do RF005, a tabela de sessões restritas do RF006, a tabela de desafios do RF007 e as tabelas técnicas Rails e Solid Queue.

## Domínios implementados

- **Cliente e contatos.** `users` é a identidade permanente. `user_emails` pertence a um usuário e reserva o e-mail canônico em todo o domínio de clientes. `user_phones` pertence a um usuário e representa até um contato WhatsApp corrente por conta. Os contatos podem ser incluídos progressivamente. A declaração opcional de maioridade e as datas opcionais de verificação são registros temporais estruturais.
- **Administração.** `admin_users` possui identidade e unicidade de e-mail próprias. A identidade administrativa é independente de `users`.
- **Cápsula coletiva.** `capsules` possui UUID permanente, administrador criador obrigatório, nome, descrição opcional em texto simples e data civil opcional. O RF011 acrescenta estado `draft`, controle de versão e preço opcional em centavos com moeda BRL explícita. O domínio administrativo acessa apenas metadados da cápsula. Alterações de data, preço ou moeda exigem reautenticação. Cada mutação é auditada na mesma transação.
- **Depósito individual.** `deposits` liga um titular e uma cápsula coletiva por duas FKs obrigatórias e restritivas. Cada associação é permanente e admite múltiplos depósitos para o mesmo par. O rascunho contém UUID, título privado opcional, estado e timestamps.
- **Identidade criptográfica.** `capsule_key_parameters` registra a associação histórica e imutável do UUID da cápsula ao ambiente, Master ID, salt, versão e geração. A criação administrativa grava ambos os registros na mesma transação. Cápsulas legadas podem receber os parâmetros por cadastro explícito. [Schema físico](SCHEMA.md)
- **Vídeo temporário.** `deposit_videos` associa até uma referência privada a cada depósito. O binário fica no SeaweedFS primário. Tipo de contêiner, tamanho e prazo ficam no PostgreSQL. O estado do vídeo acompanha o upload e a análise técnica independentemente do rascunho do depósito. O PostgreSQL guarda o resultado normalizado e os metadados técnicos autorizados.
- **Processamento de vídeo.** `deposit_video_processings` associa uma execução à versão do original. Guarda operação, perfil, estado, tentativa e metadados de resultado confirmado no primário. A substituição remove a associação antes de trocar a versão. O resultado herda o prazo original.

- **Autenticação pública.** A identidade do cliente pode guardar um digest de senha e ter múltiplas sessões no PostgreSQL. Cada sessão tem digests de token e CSRF, expiração e revogação. Contadores HMAC por IP e e-mail canônico limitam tentativas sem guardar os identificadores brutos.
- **Cadastro pendente.** O RF006 grava a identidade, 2 a 5 e-mails distintos e um WhatsApp em uma transação. A versão do cadastro e o bloqueio da identidade coordenam as correções. Uma sessão restrita autoriza consultar o próprio cadastro. Para corrigir contatos, o cliente também confirma a senha e apresenta o token CSRF e a versão atual.
- **Verificação cadastral.** Cada desafio pertence a um contato da mesma identidade. Desafios têm validade, orçamento de tentativas e consumo único. O estado `contacts_verified` é registrado quando todos os contatos requeridos estão verificados. O acesso permanece restrito ao cadastro.
- **Recuperação de senha.** Solicitações temporárias vinculam provas de e-mail ao titular e à finalidade. Códigos pessoais de uso único e notificações simuladas têm persistência própria. A redefinição preserva identidade e estado cadastral.
- **MFA de clientes.** Uma credencial ativa opcional por titular, configurações e contextos temporários, intervalo TOTP monotônico, códigos de uso único e avisos técnicos. As relações apontam apenas para identidades de clientes.
- **Estrutura administrativa.** A identidade administrativa pode guardar um digest de senha separado e as sessões futuras têm tabela própria com MFA obrigatório no schema. A emissão administrativa depende de autenticação privada e segundo fator operacional.

## Domínios previstos e relações conceituais

| Domínio | Regras de referência e relações futuras |
| --- | --- |
| Identidade e segurança | O cadastro completo requer 2 a 5 e-mails verificados e um WhatsApp verificado. A fundação de senha e sessão pública está implementada. Verificações, recuperação, segundo fator e aceites dependem dos fluxos próprios. A identidade do cliente permanece estável diante de mudanças nos contatos. |
| Administração | Identidade administrativa independente, segundo fator obrigatório e isolamento da superfície privada. Permissões e autorização de operações sensíveis serão modeladas junto dos fluxos administrativos. |
| Catálogo e cápsulas | A administração cria as cápsulas e define o preço. Publicação e suspensão de venda terão transições próprias. Após o primeiro depósito pago, RN-005 protege a data de abertura contra alterações. A regra exigirá coordenação transacional com depósitos e pagamentos. |
| Depósitos | O RF014 inicia o domínio com rascunhos. O fluxo comercial prevê vídeo obrigatório e mensagem opcional protegida até a abertura. O preço contratado, o processamento, o pagamento, a preservação, o acesso, a expiração e a eventual prorrogação têm responsabilidades distintas. |
| Criptografia | Preserve o contexto histórico por ambiente, UUID da cápsula e geração, com Master ID, salt original, versão do formato de parâmetros e versão criptográfica. O objeto usa a geração histórica e sua versão de envelope. O futuro cofre terá referências controladas. A MASTER fica offline e as Capsule Keys operacionais ficam sob o procedimento de custódia aprovado. Formato de parâmetros, versão criptográfica, versão de envelope, geração e versão comercial são dimensões independentes. |
| Armazenamento | Um objeto lógico identifica o conteúdo, depósito e finalidade, tamanho, SHA-256 esperado, versões e geração histórica. Cada réplica física representa uma localização própria com storage lógico, bucket, object key e Version ID opcional. Réplicas preservam os mesmos bytes do envelope. A futura coordenação cobre verificação, resultado incerto, recuperação e reconciliação. A quantidade de cópias em produção permanece pendente. |
| Pagamentos | Pagamento único por depósito por PIX ou cartão. Proposta técnica para preço contratado em unidade monetária mínima e código de moeda, conservado por depósito. Transações e eventos externos representam o meio de pagamento, confirmação confiável, idempotência, conciliação, reembolso e chargeback em seus respectivos estados. |
| Notificações | Eventos de comunicação se relacionam a destinatários, canais, tentativas e resultados. O contato efetivamente usado, agrupamento, reenvios e falhas permanentes dependerão das regras aprovadas. |
| Preservação e auditoria | Prever verificações de integridade, abertura programada, autorizações de prorrogação ou exclusão, execução da exclusão e incidentes. Um evento auditável identificará ator, operação, recurso, instante UTC, correlação, resultado, motivo aplicável e referências técnicas seguras, com dados pessoais minimizados. |

O esquema conceitual orienta a implementação incremental. O desenho de tabelas, cardinalidades em aberto e transições depende dos RFs respectivos. [Diagramas](ERD.md) · [Projeto Cápsula](../project/BUSINESS_RULES.md) · [Contexto criptográfico](../crypto/VERSIONING.md)

## Independência dos ciclos de vida

- Cadastro do cliente, autenticação, verificação dos contatos e recuperação são dimensões próprias. Para administração, permissões e autenticação multifator exigem garantias independentes da identidade.
- Cápsulas precisam de transições de preparação, publicação e disponibilidade para novas vendas. A data civil só poderá originar um instante UTC para jobs após decisão sobre fuso e horário.
- Depósito e pagamento precisam separar processamento, confirmação financeira, proteção/selamento, abertura e disponibilidade. Expiração, prorrogação e exclusão autorizada dependem de políticas próprias. A confirmação do pagamento e a preservação redundante íntegra precedem o selamento.
- Objeto lógico e réplica física têm ciclos distintos. Considere integridade, disponibilidade, reparação, confirmação incerta e exclusão autorizada. Notificações terão eventos e resultados por tentativa.

## Decisões e pendências

- **PD-14 e PD-18.** Fuso e corte de abertura, pagamentos em trânsito, requisitos de publicação e transições. O RF004 preserva a data civil sem resolver essas decisões.
- **PD-07, PD-15, PD-16 e PD-17.** Jurídico e retenção, prorrogação/exclusão, conta e recuperação, e comunicação. A unicidade global de WhatsApp e reutilização de contatos continuam abertas. Na futura ativação e gestão de contatos, o limite de 2 a 5 e-mails verificados exige transação e coordenação por conta.
- **PD-01, PD-08, PD-09, PD-11 e PD-13.** Fornecedores e cópias, custódia e rotação, homologação criptográfica, backup e operação. O RF cita também PD-21, cuja entrada não consta do índice oficial consultado. O alcance dessa referência permanece pendente.
- **PD-02, PD-03, PD-04 e PD-05.** Gateway, conciliação, reembolsos, comunicação e decisões financeiras. As alternativas de modelagem seguem sujeitas a aprovação.

[Índice oficial de pendências](../project/PENDING_DECISIONS.md)

A RN-005 é obrigatória quando houver depósitos pagos. Após o primeiro pagamento, a data de abertura fica fixa, a exclusão e a abertura antecipada ordinária são vedadas e mudanças de preço se aplicam apenas às novas compras. O RF011 opera apenas no estado rascunho.

O RF012 adiciona `capsule_publications` como histórico único e imutável da primeira publicação e `capsule_covers` para identificar arquivos versionados de capa. A referência em `capsules` identifica só a capa vigente. Estado administrativo e prontidão comercial são independentes. [ADR-011](../adr/ADR-011-publicacao-e-capas.md)

## Aprovação do vídeo temporário

O titular é obtido pela relação permanente entre depósito e usuário. Cada `DepositVideo` vigente tem até uma `DepositVideoApproval`. A aprovação registra origem, perfil, tamanho, SHA-256, instante e UUID da versão de conteúdo que o titular confirmou. O UUID do original é o do vídeo. O UUID do resultado processado identifica o objeto de uma tentativa de processamento. A FK composta exige que essa tentativa e o vídeo sejam do mesmo contexto. Revogação e substituição removem a aprovação vigente. Para resultado processado, o descarte físico do original mantém a linha e seus metadados técnicos.

## Custódia operacional

Cada associação `capsule_key_parameters` admite até um registro
`capsule_operational_keys`. O vínculo histórico fica dentro do ciphertext
e é conferido durante a recuperação. O HMAC da chave efetiva tem índice
único por banco. `capsule_key_custody_states` conserva a continuidade
dos segredos com uma linha protegida e imutável.
