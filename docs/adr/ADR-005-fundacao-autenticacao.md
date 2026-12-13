# ADR-005 — Fundação de autenticação e segurança

**Estado** Implementado para o perfil DEV do RF005.

Foram escolhidas sessões opacas persistidas no PostgreSQL para oferecer revogação compartilhada e expiração verificada em cada uso. Um JWT exigiria estado de revogação adicional para as mesmas garantias. Sessões no processo exigiriam afinidade e dificultariam a revogação em outra réplica. Somente credenciais bcrypt e digests de alta entropia são persistidos. O navegador recebe um cookie de sessão HttpOnly e um valor CSRF separado vinculado à mesma sessão.

CORS por origem exata, controle pré-login, validação CSRF no logout e limites de corpo antecedem operações de autenticação. Limites de tentativas por IP e identidade são janelas fixas compartilhadas no PostgreSQL, com identificadores HMAC por finalidade. Esse desenho usa a infraestrutura transacional existente e admite a latência de uma consulta ao banco em cada sessão. A expiração absoluta, a expiração por inatividade e a revogação independem da limpeza por Solid Queue.

A API pública inclui só login, identificação e logout. O perfil de clientes usa as condições estruturais do RF004. O domínio administrativo dispõe de tabelas próprias e estrutura para MFA futuro. Os fluxos, a emissão, a autorização administrativa, a segregação de papéis PostgreSQL, a topologia TLS e o isolamento de rede dependem de requisitos específicos. PD-12 e PD-16 seguem abertas. [Segurança](../security/AUTHENTICATION.md) · [Operação DEV](../operations/AUTHENTICATION_DEV.md)
