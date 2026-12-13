# ADR-010 — Isolamento e autenticação administrativa

**Estado** Implementado para DEV/test. As redes e a operação de produção continuam em homologação futura.

A mesma imagem Rails executa com perfis exclusivos. As rotas são selecionadas ao carregar a aplicação. A inicialização HTTP valida o papel PostgreSQL conectado e o perfil configurado. A rede privada administrativa e o papel próprio complementam o isolamento de rotas. O PostgreSQL é compartilhado, com permissões explícitas por serviço, sem propriedade de tabelas nos papéis operacionais. A fila permanece exclusiva do domínio público. [Matriz efetiva](../database/POSTGRESQL_ACCESS.md)

A identidade administrativa preserva `admin_users` e `admin_sessions`. Autorização de provisionamento entregue em terminal, troca da senha inicial e confirmação TOTP precedem a habilitação. Login com senha e código de recuperação abre contexto de troca, enquanto somente TOTP abre uma sessão completa. Segredos e códigos têm domínio próprio e o mesmo perfil criptográfico de referência do RF009.

Autorizações temporárias são consumidas junto das operações e o escopo inicial se limita à própria identidade e segurança. A auditoria é append-only para credenciais operacionais e registra eventos na transação das mudanças sensíveis. Propriedade do banco, auditoria externa, VPN, recuperação excepcional e rotação dependem dos procedimentos e evidências registrados na agenda técnica. [Segurança](../security/ADMINISTRATION.md) · [Backlog](../project/TECHNICAL_REVIEW_BACKLOG.md)
