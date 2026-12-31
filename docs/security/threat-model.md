# Modelo de ameaças (v0.1, rascunho)

- **Estado:** Proposta, com as quatro decisões da secção 10 já tomadas pelo utilizador. Nada aqui foi testado nem revisto por um especialista de segurança.
- **Data:** 2026-12-31
- **Âmbito:** aplicação local-first com sincronização, cifragem dos conteúdos privados e identidade por conta Google. A stack ainda não está escolhida: este documento fixa **o que se protege, de quem e com que limites**, para que as escolhas técnicas (ADR seguintes) sejam avaliadas contra ele.
- **Vocabulário de estados:** Confirmado, Preferência, Hipótese, Delegado, Pendente, Futuro.

## 1. Objetivo e leitura

Os requisitos de produto pedem que o administrador da infraestrutura não consiga ler os conteúdos privados só por ter acesso ao servidor (**Confirmado**). Isso é um requisito sobre **quem é o atacante**, e a resposta muda muito o custo e o desenho. Este documento torna essa resposta explícita e separa o que se pode garantir hoje do que depende de tecnologia ainda imatura.

## 2. Ativos

| ID | Ativo | Propriedades a proteger |
|---|---|---|
| AS1 | Conteúdos privados (tarefas, movimentos financeiros, faturas e documentos, notas) | Confidencialidade, integridade, disponibilidade |
| AS2 | Chaves (de conteúdo, de dispositivo, de recuperação) | Confidencialidade, disponibilidade |
| AS3 | Metadados (existência, tamanhos, momentos, relações, número de dispositivos) | Confidencialidade parcial |
| AS4 | Identidade e sessões (conta Google, dispositivos autorizados) | Integridade, disponibilidade |
| AS5 | Eventos de calendário importados | Confidencialidade |
| AS6 | Backups e exportações | Confidencialidade, disponibilidade |
| AS7 | Código, pipeline de build e segredos de CI/deploy | Integridade, confidencialidade |
| AS8 | Restante infraestrutura do utilizador na mesma rede | Isolamento (não ser afetada) |

## 3. Atores e capacidades

| ID | Ator | Capacidade assumida | Fase |
|---|---|---|---|
| AC1 | Atacante externo na rede | Interceta ou injeta tráfego, explora serviços expostos | 1 e 2 |
| AC2 | Administrador/operador do servidor | Lê disco, memória e tráfego do servidor; pode servir código diferente ao cliente | 1 (é o próprio utilizador) e 2 (terceiro) |
| AC3 | Fornecedor de alojamento ou backup | Acesso a discos, snapshots e redes | 1 e 2 |
| AC4 | Quem encontra ou rouba um dispositivo | Acesso físico, sem credenciais | 1 e 2 |
| AC5 | Malware no dispositivo do utilizador | Lê memória e armazenamento da app | 1 e 2 (ver não-objetivos) |
| AC6 | Atacante da cadeia de abastecimento | Dependências, imagens, ações de CI, plugins e skills adulterados | 1 e 2 |
| AC7 | Conteúdo externo hostil | Issues, PR e páginas com instruções dirigidas ao agente de IA | 1 e 2 |
| AC8 | O próprio utilizador | Erros, perda de chave, aprovação errada | 1 e 2 |
| AC9 | Outro membro de um grupo | Fora do âmbito inicial (grupos são **Futuro**) | 3 |

## 4. Fronteiras de confiança

```
[Dispositivo do utilizador]  ->  [Servidor de sincronização]  ->  [Armazenamento e backups]
  confiável (com limites)         NÃO confiável para conteúdo      NÃO confiável para conteúdo

[Google]            confiável só para identidade e calendário (vê o consentimento, não as chaves)
[GitHub / CI]       confiável para código público; sem acesso a dados reais nem a segredos de produção
[Agentes de IA]     nunca recebem dados reais; só dados sintéticos e documentação pública
```

## 5. Objetivos e não-objetivos

**Objetivos**

- SO1. O servidor, os backups e o fornecedor não leem conteúdos privados, em repouso nem em trânsito.
- SO2. Alterações maliciosas ou reordenações de dados sincronizados são detetáveis.
- SO3. Recuperação sem chave administrativa universal.
- SO4. Revogar um dispositivo impede o acesso a dados futuros.
- SO5. Funcionamento offline e dados utilizáveis sem o servidor.
- SO6. Logs e telemetria sem conteúdo privado.
- SO7. Cadeia de abastecimento e pipeline com permissões mínimas e verificações.
- SO8. Dados de teste exclusivamente sintéticos.

**Não-objetivos (aceites explicitamente)**

- NO1. Dispositivo comprometido com a sessão desbloqueada.
- NO2. Coação física do utilizador.
- NO3. Anonimato de rede ou ocultação de endereços IP.
- NO4. Ocultar por completo volume e momentos de utilização ao servidor.
- NO5. Revogar cópias que um dispositivo já decifrou antes da revogação.
- NO6. Garantir, na **web**, proteção contra um operador malicioso do servidor (ver T1).

## 6. Duas fases de ameaça (Preferência: faseado)

**Fase 1 — self-hosting, em que o administrador é o próprio utilizador.** O risco principal deixa de ser um operador malicioso e passa a ser fuga ou intrusão no servidor, roubo de backups, fornecedor de alojamento, erros de configuração e perda de dispositivos. A cifragem de ponta a ponta continua justificada, porque limita o dano de cada um destes cenários.

**Fase 2 — operador terceiro (serviço para outras pessoas).** Um operador que distribui o cliente web consegue, em teoria, servir código adulterado. Para esta fase, a garantia credível exige um **cliente distribuído de forma independente do servidor** (por exemplo uma aplicação Android instalada e assinada separadamente), com versões assinadas e, se possível, builds reprodutíveis. A web fica como modo de conveniência, com garantias menores e comunicadas ao utilizador.

## 7. Ameaças e mitigações candidatas

As mitigações são **candidatas**, não decisões. Cada uma exige ADR próprio.

| ID | Ameaça | Atores | Mitigações candidatas | Residual / dependência |
|---|---|---|---|---|
| T1 | Servidor serve código web adulterado que rouba chaves | AC2 | Cliente Android assinado como referência; CSP estrita e SRI para reduzir injeções; acompanhar integridade de sites (WAICT) e transparência | **Alto na web.** Os mecanismos padrão ainda não existem nos navegadores |
| T2 | Metadados de sincronização expõem padrões | AC2, AC3 | Identificadores opacos, envio em lotes, preenchimento opcional | Médio: existência, tamanhos e tempos continuam visíveis (NO4) |
| T3 | Perda de todas as chaves | AC8 | Dispositivos autorizados e chave de recuperação independente; perda definitiva aceite se tudo se esgotar | Aceite (P49) |
| T4 | Exposição da chave de recuperação | AC4, AC8 | Forma de apresentação e armazenamento a decidir; regenerar invalida a anterior | Cópias antigas não se recolhem |
| T5 | Dispositivo perdido ou roubado | AC4 | Armazenamento local cifrado, chaves no armazém seguro do sistema, bloqueio por inatividade, revogação individual | Dados já no dispositivo (NO5) |
| T6 | Revogação offline: o dispositivo revogado ainda sincroniza | AC4, AC5 | Rotação de chaves por época; recusa de operações com chave antiga | Médio. A política offline é **Delegado** (P31) |
| T7 | Conta Google comprometida | AC1 | A identidade não dá acesso às chaves; mesmo autenticado, o atacante não decifra | Pode apagar ou corromper dados no servidor. Backups versionados mitigam |
| T8 | Calendário: tokens e consentimento | AC1, AC6 | Pedido de leitura mínimo; tokens apenas no dispositivo; autorização separada do login | Em modo de teste os tokens expiram ao fim de 7 dias; verificação pode ser exigida. Decidido: modo de teste com reautorização semanal (secção 10) |
| T9 | Notificações revelam conteúdo | AC4 | Lembretes agendados localmente no Android, sem servidor de push; valores ocultos por defeito; na web, só dentro da aplicação | Baixo |
| T10 | Documentos e faturas processados por terceiros | AC3 | Processamento local primeiro; nenhum serviço externo sem aprovação explícita | Depende de testes de OCR e QR |
| T11 | Credenciais bancárias ou fiscais | AC2, AC3 | Fora do âmbito inicial; se existirem, apenas no dispositivo e nunca no servidor | Futuro |
| T12 | Backups expostos ou adulterados | AC3 | Cifrar antes de sair do dispositivo; versionados; restauro testado; chaves separadas | Eliminação (RGPD) versus histórico por decidir |
| T13 | Logs e erros com dados privados | AC2 | Sem conteúdo nos logs; sem analytics de terceiros por defeito | Baixo |
| T14 | Dependência, imagem, ação de CI ou plugin adulterado | AC6 | Versões e digests fixados, Dependabot, scanners em Docker, revisão do código de plugins, instalação individual aprovada | Médio. Catálogos não são auditorias |
| T15 | Instruções maliciosas em Issues, PR ou páginas | AC7 | Conteúdo externo é dados, não instruções; sem segredos para PR externas; token com permissões mínimas | Baixo com disciplina |
| T16 | Agentes de IA com dados reais | AC7, AC8 | Só dados sintéticos; instância pessoal sem acesso do agente | Baixo |
| T17 | Servidor altera, apaga ou reordena operações | AC2 | Autenticação de cada operação (cifra autenticada, com contexto), deteção de reversão de estado | O servidor pode negar serviço. Cópias locais e backups mitigam |
| T18 | Criptografia mal implementada | todos | Apenas bibliotecas e protocolos reconhecidos; nada inventado; revisão independente antes de dados reais | Condição para sair da fase de protótipo |
| T19 | Fuga de contexto privado no repositório público | AC8 | Contexto privado fora do repositório; lista de termos bloqueados; secret scanning e push protection; revisão do histórico antes de cada publicação | Baixo |

## 8. O que o servidor verá (hipótese de trabalho)

**Visível:** que a conta existe, o identificador estável da conta, o número e identificadores opacos de dispositivos, o volume de operações, os tamanhos aproximados e os momentos de sincronização.

**Não visível (objetivo):** títulos, descrições, valores, categorias, nomes de documentos, conteúdo de faturas e notas.

Outros projetos que sincronizam dados cifrados reconhecem o mesmo limite: o conteúdo fica protegido, mas o servidor continua a ver acessos, momentos e tamanhos. Reduzir isto é possível, mas custa complexidade e desempenho, por isso não é objetivo de partida.

## 9. Condicionantes técnicas observadas

- **Web e código servido pelo servidor:** TLS e CSP não impedem um servidor legítimo mas malicioso de servir código adulterado. Existem propostas (integridade de sites inteiros, registos públicos de transparência), ainda em fase de protótipo ou investigação. A transparência torna a adulteração auditável, não a impede.
- **Chave derivada de uma passkey (extensão PRF do WebAuthn):** o suporte depende do autenticador, do sistema operativo e do navegador, e é desigual. Exige deteção de capacidades e alternativa. Não se assume disponibilidade no Android sem testar.
- **Google OAuth:** em modo de teste, as autorizações expiram ao fim de 7 dias. Publicar a aplicação pode exigir verificação de âmbitos sensíveis. Não se encontrou isenção documentada para uso pessoal.
- **Sincronização cifrada:** padrões conhecidos mantêm o conteúdo secreto e exigem algum acesso a metadados pelo relay. Ainda não existe escolha de protocolo.

## 10. Pendentes e investigações seguintes

**Decisões do utilizador (2026-12-31)**

1. **Confirmado (aceitação condicionada):** na fase 1, a web é servida pelo próprio servidor do utilizador, sem garantia contra operador malicioso (apenas contra fuga e intrusão). Reavaliar antes da fase 2.
2. **Confirmado:** o cliente Android assinado é a referência de segurança na fase 2.
3. **Confirmado:** o servidor pode ver volume, momentos e número de dispositivos.
4. **Confirmado:** calendário em modo de teste, com reautorização semanal. Rever se a verificação do Google passar a ser necessária.

**Investigações, por ordem sugerida (cada uma termina em ADR)**

1. Plataforma e armazenamento local (PWA, multiplataforma, nativo).
2. Sincronização e cifragem em conjunto (CRDT, registo de eventos, relay).
3. Hierarquia de chaves, recuperação e uso de passkeys (com alternativa).
4. Alojamento (doméstico, nuvem, híbrido).
5. Google OIDC e âmbitos do calendário.
6. Backups, retenção e eliminação.

## 11. Limitações deste rascunho

- Nada foi implementado nem testado.
- As fontes são documentação e artigos, não auditorias. Preços, suporte e estado de normas devem ser revalidados.
- Falta revisão independente (análise adicional por outra ferramenta e revisão humana) antes de aprovar.

## Fontes

- Mozilla, [Trustworthy JavaScript for the Open Web](https://hacks.mozilla.org/2026/05/trustworthy-javascript-for-the-open-web/)
- Cloudflare, [Improving the trustworthiness of JavaScript on the web](https://blog.cloudflare.com/improving-the-trustworthiness-of-javascript-on-the-web/)
- CISPA, [Trust on Reload: securing browser-based end-to-end encryption](https://cispa.de/en/research/publications/213253-trust-on-reload-securing-browser-based-end-to-end-encryption)
- Yubico, [Developer's guide to deriving keys with WebAuthn PRF](https://developers.yubico.com/WebAuthn/Concepts/PRF_Extension/Developers_Guide_to_PRF.html)
- Ink & Switch, [Keyhive](https://www.inkandswitch.com/project/keyhive/)
- Google, [Gerir o público da aplicação (OAuth)](https://support.google.com/cloud/answer/15549945) e [verificação de âmbitos sensíveis](https://developers.google.com/identity/protocols/oauth2/production-readiness/sensitive-scope-verification)
- OWASP, [Cryptographic Storage Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cryptographic_Storage_Cheat_Sheet.html)
- IETF, [RFC 9420 (MLS)](https://www.rfc-editor.org/rfc/rfc9420)
