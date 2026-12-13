# ADR-006 — Cadastro e sessões restritas

**Estado** Implementado para DEV e test explicitamente habilitados.

O cadastro cria um usuário permanente, uma credencial BCrypt, os contatos ainda não verificados, a autodeclaração e a primeira sessão restrita em uma transação. A alternativa de uma identidade temporária exigiria promover registros e reconciliar reservas. O caminho adotado preserva o UUID até a futura ativação e deixa a unicidade de e-mail com o PostgreSQL.

A fase inicial combina estados `incomplete` e `pending_verification`. A migration mantém a elegibilidade estrutural usada pelo RF005. Sessões restritas têm tabela e cookies próprios, evitando misturar permissões de cadastro e autenticação normal. A retomada exige credencial e contato associado, com resposta genérica de falha.

A alteração de contatos exige senha, Origin, CSRF e versão corrente. A alternativa de ordem de chegada teria permitido sobrescrita de edição iniciada antes de outra alteração. Locks no usuário e nos contatos e versão otimista em cada envio tornam o conflito explícito. O commit inclui rotação da sessão e revogação de todas as sessões restritas anteriores da conta.

Os limites de cadastro usam escopos PostgreSQL próprios sob HMAC. A reserva de endereços pendentes conserva o índice único atual, mas mantém risco de abuso e inferência. Resolução futura inclui verificação e reserva de contatos no RF007, recuperação, proteção de borda e decisões de PD-04, PD-07, PD-12, PD-16 e PD-17. [Segurança](../security/REGISTRATION_SECURITY.md) · [Locks Rails](https://api.rubyonrails.org/classes/ActiveRecord/Locking/Pessimistic.html)
