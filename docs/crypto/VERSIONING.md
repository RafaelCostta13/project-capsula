# Proposta v1 · Versionamento e recuperação

| Identidade | Função | Valor inicial proposto |
| --- | --- | --- |
| crypto_version | Seleciona a receita HKDF, incluindo contexto e codificação | 1 |
| envelope_version | Seleciona o layout, a cifra, o AAD e o escopo do digest | 1 |
| master_id | Identifica uma geração de MASTER dentro do ambiente, sem revelar a chave | Rótulo opaco único por geração |
| key_generation | Seleciona o registro operacional histórico dentro da cápsula | 1 |

A versão comercial não seleciona receitas criptográficas. O catálogo preserva por ambiente e por (capsule_uuid, key_generation) uma associação imutável com master_id, salt original e crypto_version. Preservar a especificação exata do contexto por versão. Na candidata inicial só é reconhecida a combinação de versões e geração 1. O identificador de geração da chave não alimenta o HKDF v1. Incrementá-lo sozinho reproduziria a mesma chave. Nenhuma rotação está definida.

Novas codificações de info, salt, UUID ou HKDF exigem nova versão de derivação. Mudança no formato, no AAD, na tag ou na interpretação dos bytes exige nova versão de envelope. Conservar receitas, leitores, vetores e associações históricas enquanto houver objetos dependentes, inclusive em backups. Rejeitar versões ou gerações desconhecidas antes de usar a chave. Não experimentar versões em sequência nem substituir parâmetros ausentes por valores padrão.

**Procedimento conceitual.**

1. Localizar o registro histórico confiável da cápsula e do objeto, incluindo ambiente, ambas as versões, gerações, salt, UUIDs, tipo e digest. Recuperar o envelope íntegro, com nonce, ciphertext e tag, ou referência autenticada equivalente. Manter documentação do contexto e vetores da versão.
2. Em máquina offline, selecionar a MASTER física correspondente ao ambiente e master_id. Validar seus 32 bytes e a estrutura dos parâmetros. Um rótulo seleciona uma candidata, mas não autentica seu conteúdo.
3. Reproduzir o OKM usando exatamente a receita histórica. Repetir com os mesmos bytes reproduz a mesma chave inclusive quando a MASTER fornecida está errada.
4. Confirmar a chave pela autenticação bem-sucedida de um objeto conhecido com identidade e AAD esperados obtidos da referência confiável. O SHA-256 do envelope sozinho independe da chave. Se a tag falhar, descartar o resultado e revisar a origem de chave, registro e objeto. Sem referência autenticável, classificar a reprodução como **não confirmada**.

Perder a MASTER correta e a chave operacional pode tornar a cápsula irrecuperável. Perder salt, identidade ou interpretação histórica também pode impedir recuperação. A autenticação de um objeto comprova correspondência para aquele contexto e não demonstra completude de um backup. A autorização para retomar escritas depende separadamente da história das reservas de nonce.
