# Segurança da verificação cadastral

A API aceita somente UUID do contato e canal na emissão. O destinatário vem do banco e precisa pertencer à sessão restrita. Origin exato, CSRF, JSON limitado e `Cache-Control: no-store` seguem o RF006. A confirmação aceita uma string de seis dígitos e verifica finalidade, titularidade, versão, entrega, prazo, orçamento e consumo anterior.

O CSPRNG gera seis dígitos, incluindo zeros à esquerda. O HMAC-SHA256 usa uma chave externa exclusiva e vincula código, desafio, titular, canal, finalidade, contato, versão e destinatário. A confirmação compara os digests em tempo constante. O mesmo código numérico em outro contexto tem digest distinto.

A fila guarda somente o UUID do desafio. Uma segunda chave externa exclusiva protege o transporte temporário com `ActiveSupport::MessageEncryptor` e AES-256-GCM. O pacote tem finalidade igual ao UUID e o mesmo prazo de validade do desafio. O worker revalida o estado antes da entrega. A carga é descartada após sucesso simulado, invalidação ou limpeza de expirados. API e worker filtram campos sensíveis. O adaptador nunca publica códigos ou mensagens reais. [MessageEncryptor](https://api.rubyonrails.org/classes/ActiveSupport/MessageEncryptor.html)

Locks no titular serializam edição, entrega, confirmação e fechamento da etapa. Trocar o telefone incrementa a versão e revoga o desafio no mesmo commit. Excluir e-mail pendente remove seu desafio pela FK. Reenvio preserva os orçamentos e invalida o desafio anterior. Retentativas do worker usam o mesmo UUID e a mesma carga. A tentativa de usuário só é contabilizada para um desafio corrente entregue, e o último erro revoga o código. Falhas indistintas evitam indicar o estado de desafio alheio.

A conclusão exige todos os e-mails cadastrados (dois a cinco), o WhatsApp, autodeclaração e credencial. A sessão continua restrita. O login normal mantém bloqueadas as contas criadas pelo cadastro do RF006 e RF007. Expirar um desafio mantém as reservas. Antes da abertura pública, faltam decisões de recuperação e liberação de reservas, revisão jurídica e proteção de borda. [Pendências](../project/PENDING_DECISIONS.md)
