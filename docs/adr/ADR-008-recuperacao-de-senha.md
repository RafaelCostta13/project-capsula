# ADR-008 — Recuperação de senha em DEV

**Estado** Implementado para development e test com habilitação explícita.

A abertura cria um contexto opaco para qualquer e-mail sintaticamente válido, guarda apenas seu HMAC e não consulta a conta. Ao pedir o primeiro desafio, o contexto pode ser vinculado a uma conta elegível e ao e-mail verificado informado na abertura. Pedidos sem envio usam a mesma forma de resposta. O segundo e-mail é informado explicitamente depois da prova do primeiro.

Os desafios do RF007 passam a ter três finalidades isoladas no banco. O HMAC de recuperação inclui a solicitação e o destinatário, e a prova permanece vinculada ao endereço corrente. Senha atual, prova dedicada de e-mail e a mesma sessão normal ou restrita autorizam a emissão de um código pessoal aleatório de 256 bits. O SHA-256 persistido serve para comparar esse código de alta entropia. Os PINs de seis dígitos continuam usando HMAC-SHA256.

Login, retomada e redefinição usam o mesmo lock PostgreSQL no usuário. A transação de redefinição grava a senha, consome ou revoga o código pessoal, encerra solicitações, revoga sessões e grava as intenções de aviso. Solid Queue compartilha o banco e persiste apenas os UUIDs dos trabalhos. O envio simulado é posterior ao commit e sua falha não reverte a alteração. [Locks do Rails](https://api.rubyonrails.org/classes/ActiveRecord/Locking/Pessimistic.html) · [Integridade transacional da fila](https://guides.rubyonrails.org/active_job_basics.html#transactional-integrity-on-jobs)

Atualize todas as instâncias antes de habilitar o recurso, pois versões antigas ainda separam a validação da senha da emissão de sessão no login. A política DEV mantém PD-04, PD-07, PD-12, PD-16 e PD-17 em aberto. [Segurança](../security/PASSWORD_RECOVERY.md) · [Backlog técnico](../project/TECHNICAL_REVIEW_BACKLOG.md)
