# Capsule Web — UX e jornadas v1.0

**27/12/2026 | Protótipo aprovado visualmente, não implementação.** Referências normativas: PROJECT_SPECIFICATION.md, BUSINESS_RULES.md (RN-001 a RN-029), SECURITY.md, ARCHITECTURE.md e decisões posteriores aprovadas. As rotas abaixo são referências de design, não endpoints API nem contratos definitivos de Vue Router.

## 1. Arquitetura da experiência
Aplicação pública e área individual autenticada, independente do Admin. Experiência jovem e emocional, priorizando leitura mobile, clareza de participação e acompanhamento das memórias. PublicLayout, AuthLayout, CustomerLayout, CheckoutLayout e ErrorLayout. O usuário nunca cria uma cápsula coletiva, nunca vê conteúdo de outros participantes nem compartilha link de conteúdo privado publicamente.

Header público: marca provisória, Início, Explorar, Como funciona e Entrar. Área autenticada: Explorar, Minhas memórias, conta e notificações; Home pessoal e Perfil. Bottom Navigation mobile: Início (conta), Explorar, Memórias e Perfil. Footer: Ajuda, termos e privacidade; conteúdo jurídico final pendente. Ocultar navegação ampla em checkout se ajudar foco; preservar saída/retorno seguro e estado de progresso permitido.

## 2. Inventário de telas
| Tela / rota conceitual | Conteúdo e ações | Estados/aceite |
|---|---|---|
| Landing / | hero editorial, proposta clara, catálogo em destaque, etapas do serviço, CTA | visitante entende que é para si, vídeo e data futura |
| Catálogo /catalogo | cards por edição, pesquisa/ordem, data/preço/contagem agregada | carregando, vazio, erro, disponível/suspensa conforme API; sem escassez fictícia |
| Detalhe /catalogo/:id | nome, descrição, capa, abertura, contagem, preço único, participar | bloquear nova compra se indisponível, informar restrição de conteúdo e 60s |
| Login /login | e-mail verificado, senha, entrar, recuperação/cadastro | erros e 2FA quando habilitado; preservar destino seguro |
| Cadastro /cadastro | nome, 2–5 e-mails distintos, WhatsApp, senha, declaração 18+, aceites | sem CPF; verificação obrigatória; não pedir dados de cartão |
| Verificação /verificar | status por contato e instruções de código | reenvio/expiração conforme RF; concluir só quando requisitos verificados |
| Recuperação /recuperar | contato verificado, código de recuperação de uso único, etapas de validação | fluxo exato ainda pendente; não sugerir bypass ou revelar existência de conta |
| Conta /conta | próxima abertura, quantidade de memórias, revisão de contatos | sem memórias, erro, carregamento, estado parcial |
| Memórias /memorias | lista/cards, filtros por estado, nova memória | título opcional, data, estado, ID; múltiplos depósitos por cápsula |
| Detalhe /memorias/:id | metadados e estados separados de pagamento/preservação/depósito, data | ações autorizadas dependem de API; nunca preview selado |
| Checkout /checkout | etapas da seção 3 | retorno, cancelar/retry seguros; não duplicar pagamento/depósito |
| Abertura /memorias/:id | player, mensagem privada, download, fim de janela | titular autorizado, data e prazo do servidor; falha de entrega não impede abertura |
| Expirada /memorias/:id | prazo encerrado, orientação e suporte | sem player/download; prorrogação excepcional não garantida |
| Perfil /perfil | nome, 2–5 e-mails, WhatsApp, segurança, 2FA opcional, privacidade, sair | alterações sensíveis verificadas; código de recuperação protegido |
| Notificações /notificacoes | eventos, datas, contextualização, links seguros | estados reais, não revelar dados de terceiros |
| Informações /como-funciona, /ajuda, /privacidade, /termos | explicação, FAQ, contato e documentos | placeholders jurídicos não são termos comerciais válidos |
| Erro/indisponibilidade | mensagem, retorno/retry quando seguro | não revelar stack trace nem dados sensíveis |

## 3. Jornada de depósito
Selecionar uma cápsula disponível (RN-001 a 005) → autenticar/verificar a conta → etapa de vídeo → revisão → preservação temporária → pagamento único → selamento definitivo → área pessoal.

| Etapa | UI e condições de avanço |
|---|---|
| 1. Cápsula | mostrar data/valor por depósito; confirmar escolha e privacidade. Validar disponibilidade, corte de participação e preço no servidor. |
| 2. Vídeo | obrigatório, até 60s, seleção local acessível; compressão prioritária no navegador, fallback servidor conforme Video Lab. Validação técnica independente pelo backend. Formatos/limites ainda pendentes; meta de 30–40 MB, não proibição fixa. |
| 3. Revisão | player da versão processada, título opcional visível antes da abertura, mensagem opcional protegida; aprovar explicitamente antes de pagar. Alteração posterior invalida aprovação/preservação afetada. |
| 4. Preservação | criptografia backend após aprovação, cópias temporárias redundantes e integridade verificadas conforme contrato aprovado. Mostrar progresso mensurável ou processamento indeterminado, sem simular porcentagem. |
| 5. Pagamento | valor real por depósito, PIX/crédito, sem assinatura; gateway/checkout/parcelamento/estorno ainda pendentes. Estado confirmado confiável, conciliação e falha separados. Não selar por clique/retorno do provedor. |
| 6. Selamento | confirmar somente após pagamento confirmado e preservação redundante íntegra e protegida. Comprovante definitivo após selo. Em falha pós-pagamento: informar acompanhamento e evitar perda de conteúdo pago. |

Compra incompleta: temporários 24h conforme RN-009; jamais excluir automaticamente conteúdo pago ou em conciliação. Janela, relógio de servidor e política de transição dependem do backend; não usar contagem local como autorização. Não reproduzir, editar, substituir, baixar ou excluir memória selada pelo fluxo normal. Não enviar para terceiros. Corte comercial no penúltimo dia anterior à abertura; horário e transações em curso pendentes.

## 4. Pós-selamento e abertura
- Acompanhar título opcional, datas, contagem regressiva, estado de preservação e identificação. Confirmação semestral baseada em verificações reais, atualizar contatos; falta de resposta não causa descarte.
- Abertura automática na data prevista, independente de notificações. Link seguro não contém vídeo em anexo; autenticação/autorização de titular obrigatórias. Oferecer reprodução e download por 90 dias após abertura, informar data final; não confundir download registrado com cópia efetivamente guardada.
- Após janela: bloquear acesso, informar atendimento; aguardar autorização administrativa de exclusão. Prorrogação excepcional de 30 dias só após validação e autorização, quando conteúdo íntegro e disponível. Marco/repetição/granularidade ainda pendentes.
- Abertura antecipada ordinária não existe. Pedido de exclusão de conta é fluxo distinto com validação, informação de consequências e análise quando aplicável. Direitos legais sujeitos a procedimento e revisão jurídica.

## 5. Conta, segurança e comunicação
Login por e-mail verificado e senha; sem login social inicial. 2FA cliente opcional; recuperação com contatos verificados e código aleatório protegido por hash e uso único conforme RF. Nunca expor o código em logs. Alteração de contatos exige novo contato verificado, identidade validada e notificação a contatos anteriores, mantendo mínimo cadastral. Sem CPF no cadastro. Não coletar biometria, endereço ou dados de cartão para cadastro.
E-mail canal principal; WhatsApp em verificação, selo, acompanhamento semestral, abertura e dias 83/89. Lembretes e-mail dia 30/60; pagamento confirmado e-mail. Notificação não substitui autorização de leitura. Templates, fornecedores e reenvio pendentes (RN-024/025).

## 6. Critérios de avaliação
- Navegação em mobile/desktop, ambos os temas, teclado e zoom. Revisão real acessível, avisos de progresso e erros.
- Usuário sabe a data, preço, destinatário e restrições antes de pagar; pagamento pendente não parece selamento.
- Estado expirado/selado nunca exibe conteúdo privado. A autorização é verificada pelo backend a cada acesso.
- Erros de upload, processamento, pagamento, preservação e abertura permitem encaminhamento seguro, sem declarar sucesso inexistente.
- Dados do protótipo (anos, valores, IDs, quantidades, data de referência e mensagens) são ilustrativos. Não converter mocks em regras/contratos.

Referências visuais: prototype/Projeto_Capsula_Prototipo.html, prototype/home.png, prototype/mobile.png. Ver PROTOTYPE_GUIDE.md para limites.
