# Projeto Cápsula — Especificação oficial

**Versão:** 1.0 de planejamento | **Data:** 06/12/2026 | **Estado:** base para desenvolvimento; não representa produto implementado.

## 1. Visão
Plataforma de cápsulas do tempo digitais: preservar vídeos e mensagens privadas para devolução ao próprio titular em uma data futura. A administração cria cápsulas coletivas; cada participante compra depósitos individuais, sem acesso aos conteúdos de terceiros. O negócio preserva memórias, não explora dados pessoais.

## 2. Escopo inicial
Cadastro e recuperação de conta; catálogo de cápsulas; depósitos múltiplos; processamento e aprovação do vídeo; pagamento único por depósito por PIX ou crédito; criptografia e armazenamento redundante; selamento; abertura automática; reprodução e download autorizados; notificações; prorrogação excepcional; exclusão autorizada; administração isolada e monitoramento.

Fora do escopo inicial: aplicativos Android/iOS, contas de menores ou familiares, envio a terceiros, cápsulas criadas pelo cliente, limite comercial de vagas, abertura antecipada ordinária, moderação semântica rotineira, publicidade personalizada baseada em dados e treinamento de IA com memórias. PWA, pacotes promocionais e outros meios de pagamento não aprovados ficam para avaliação futura.

## 3. Jornada
1. Cadastro/login e verificação de contatos.
2. Seleção de cápsula disponível; upload de vídeo de até 60 segundos.
3. Compressão prioritariamente no dispositivo, com contingência no servidor; validação técnica obrigatória pelo backend.
4. Pré-visualização e aprovação pelo usuário; título e mensagem opcionais.
5. Criptografia e gravação temporária redundante com verificação de integridade antes do pagamento, conforme desenho de referência.
6. Pagamento; confirmação confiável; proteção definitiva e selamento. O comprovante definitivo só é emitido após confirmação das condições de preservação.
7. Preservação até a data de abertura, sem acesso antecipado; comunicação semestral.
8. Abertura automática; notificações com link seguro; acesso apenas pelo proprietário por 90 dias.
9. Expiração; eventual prorrogação administrativa de 30 dias; exclusão física somente mediante autorização administrativa.

## 4. Ecossistema
| Projeto | Finalidade |
|---|---|
| capsule-api | Backend Rails API Only; monólito modular; regras de negócio e integrações |
| capsule-web | Frontend público independente |
| capsule-admin | Aplicação administrativa independente e privada |
| capsule-key-manager | Utilitário offline de geração, derivação e recuperação de chaves |
| capsule-video-lab | Laboratório independente de compressão e desempenho |

Nomes de repositórios são referências de trabalho. Android/iOS poderão consumir a mesma API futuramente.

## 5. Princípios de engenharia
Simplicidade operacional para um único responsável; segurança por padrão; privacidade; preservação e recuperação; independência de fornecedores; documentação contínua; testes proporcionais ao impacto; automação rotineira com aprovação humana para operações irreversíveis.

## 6. Governança documental
Esta especificação é o índice da base oficial. BUSINESS_RULES.md detalha regras; ARCHITECTURE.md define desenho técnico; SECURITY.md define controles; ROADMAP.md registra sequência aprovada; PENDING_DECISIONS.md registra questões abertas. Uma proposta não é decisão aprovada. Em caso de conflito, consultar a decisão mais recente explicitamente aprovada e atualizar os documentos conjuntamente.

Cada repositório terá AGENTS.md, README.md, skills pertinentes, documentação e testes próprios. RFs incrementais em um único bloco Markdown, com critérios de aceitação; não prescrever branches (geridas pelo responsável). Documentar alterações relevantes e resultados dos testes. Não registrar segredos nos documentos ou no Git.

## 7. Ciclo de vida das cápsulas

A publicação administrativa valida cadastro, capa e prazo civil e registra a primeira publicação. A comercialização depende também de autorização explícita e prontidão operacional e homologação da plataforma. O RF012 implementa rascunho, publicação, suspensão, retomada e retorno a rascunho em DEV/test. O encerramento de vendas, a abertura e a conclusão do ciclo dependem de mecanismos futuros. [Regras](BUSINESS_RULES.md) · [Plano de homologação](HOMOLOGATION_PLAN.md)

## 8. Condições de lançamento
A conclusão do planejamento não equivale à prontidão comercial. São necessários validação criptográfica, testes do laboratório de vídeo, integração e homologação, recuperação comprovada, seleção dos fornecedores, sustentabilidade financeira e revisão jurídica/privacidade, entre outras pendências registradas.
