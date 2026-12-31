# ADR-0001: controlos de execução do agente (Docker e permissões)

- **Estado:** Proposta (rascunho, por rever e testar)
- **Data:** 2026-12-31

## Problema
Garantir que build, testes e dependências correm apenas em Docker, e que o agente não altera os mecanismos que o supervisionam. Instruções e skills orientam o comportamento, mas não o impõem.

## Alternativas consideradas
1. Só instruções (`CLAUDE.md`). Não impõe nada.
2. Regras de permissões do Claude Code. Impõem, mas a sintaxe e o alcance no Windows têm de ser testados.
3. Hook `PreToolUse` com validação própria. Impõe e permite regras finas, mas corre no anfitrião e, se falhar com código diferente de 2, não bloqueia.
4. Executar o próprio agente num ambiente isolado (por exemplo WSL2 com sandbox ou microVM). Mais forte, mas fora do fluxo atual (Claude Desktop) e por investigar.

## Decisão (proposta)
Combinar 2 e 3, com `CLAUDE.md` como orientação e o wrapper `scripts/dc.ps1` como única porta de entrada para Docker. O guard é código de controlo, não código da aplicação, e é a exceção assumida à regra «tudo em Docker». Falha fechada: erro interno bloqueia.

## Fundamento
Dois mecanismos independentes reduzem o risco de um deles falhar ou estar mal configurado. O daemon Docker é partilhado com outros projetos do utilizador, pelo que a distinção por prefixo `lm-` e etiqueta é essencial.

## Consequências
- Há falsos positivos (por exemplo comandos com `;` dentro de texto) que se resolvem caso a caso, com aprovação.
- Os ficheiros de controlo só são alterados pelo utilizador.
- É obrigatória uma bateria de testes negativos antes de ativar (`scripts/test-guard.ps1`), incluindo um teste de que o hook realmente dispara.
- Não substitui validação externa: é requisito para a transição B→C.

## Condições de revisão
Falhas nos testes, bloqueios indevidos frequentes, mudança de ferramenta ou de plataforma de execução do agente.
