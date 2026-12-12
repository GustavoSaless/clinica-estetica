# Clínica de Estética — Sistema de Gestão

Flutter (Web para computador, Android, iOS) + Supabase (Postgres, Auth, RLS). Um só código; no computador roda como site (`flutter build web`).

## O que a Fase 1 entrega

- **Login da equipe** (e-mail e senha). Sem área de paciente, sem cadastro público.
- **Cadastro de pacientes**: nome, nascimento, CPF (validado e único), telefone, WhatsApp, e-mail, endereço. A data de cadastro é automática.
- **Busca inteligente por nome**: aceita parte do nome e ignora acentos e maiúsculas ("concei" encontra "Conceição").
- **Busca restrita por CPF/telefone**: exige reconfirmar a senha. Fora dela, o CPF aparece mascarado (`***.456.789-**`).
- **Anamnese fixa (31 perguntas do modelo oficial)**:
  - criada **automaticamente pelo banco** quando a paciente é cadastrada;
  - as perguntas não podem ser editadas, reordenadas, excluídas nem acrescentadas: elas ficam no código e o banco **rejeita** qualquer chave fora de 1..31 (a opção "Não sabe" só é aceita na 18);
  - estados: **Rascunho → Finalizada → Atualizada**. Uma ficha finalizada nunca volta a rascunho e nunca fica bloqueada para edição;
  - botões: Salvar rascunho, Salvar e finalizar, Editar respostas, Salvar alterações, Cancelar edição, Visualizar ficha, Exportar PDF, Imprimir, Histórico de versões;
  - para finalizar, todas as perguntas precisam ter Sim/Não marcado (as que faltam aparecem em vermelho).
- **Histórico de versões**: cada salvamento gera uma versão com data, horário, responsável e respostas anteriores e atuais. A tela mostra o "antes → depois" de cada pergunta alterada. As versões são **imutáveis**: um trigger bloqueia UPDATE/DELETE, inclusive para o admin do banco.
- **Prontuário** com cabeçalho (nome, idade, situação da anamnese, botões de WhatsApp e ligação) e as abas Dados pessoais, Anamnese, Observações e Linha do tempo.
- **Linha do tempo** alimentada pelo banco: cadastro, rascunhos, finalização, atualizações e observações.
- **Auditoria**: alterações no cadastro e nas observações guardam os dados antigos e novos.
- **Dashboard**: total de pacientes, cadastros do mês, anamneses pendentes e finalizadas, últimas cadastradas e atalhos.
- Layout responsivo: menu lateral no computador e tablet, barra inferior no celular.


## O que a Fase 2 entrega

- **Agenda** integrada ao prontuário:
  - **calendário do mês** ao lado da agenda (acima, no celular): os pontinhos mostram os dias com agendamento, e tocar no dia abre a grade de horários dele;
  - **grade de horários** do dia (8h–20h) com linha da hora atual; um toque num horário livre já abre o agendamento;
  - visão **Semana**;
  - novo agendamento com paciente já cadastrada ou cadastro na hora, procedimento, data, horário, duração e observações;
  - horários livres também aparecem no formulário de agendamento (expediente ajustável em `lib/core/clinic_config.dart`);
  - status com cores: Agendado, Confirmado, Em atendimento, Concluído, Cancelado e Não compareceu;
  - ações: confirmar, iniciar, registrar atendimento, reagendar, cancelar, registrar falta e agendar novamente;
  - **conflito de horário bloqueado no banco** por uma *exclusion constraint*. Cancelados e faltas liberam o horário.
- **Atendimentos (sessões)**:
  - data e horário, procedimento, região tratada, produtos, observações, evolução, recomendações pós-procedimento e valor cobrado;
  - pagamento no ato (opcional), com valor recebido, forma de pagamento e saldo pendente automático;
  - registrar um atendimento a partir da agenda marca o agendamento como Concluído;
  - toda edição fica no **histórico de alterações**, com antes → depois.
- **Pagamentos**: parciais e ilimitados, até o saldo. Formas: Pix, dinheiro, crédito, débito e outros. Pagamentos não são editados nem apagados. Para corrigir, use o **estorno com motivo**: o lançamento fica riscado e deixa de contar como recebido.
- **Financeiro**:
  - por dia, semana ou mês: recebido, cobrado, pendente do período, pendente total, despesas e lucro estimado (recebido − despesas);
  - recebido por forma de pagamento e procedimentos mais realizados;
  - listas de pagamentos, pendentes (quem deve) e despesas.
- **Despesas** com categoria e forma de pagamento. Para corrigir uma despesa, use o estorno com motivo.
- **Catálogo de procedimentos** com preço e duração padrão. Ele preenche a agenda e o atendimento, e o valor pode ser ajustado em cada caso.
- **Calculadora**:
  - teclado com + − × ÷ e % (200 + 10% = 220);
  - soma de procedimentos, que pode puxar itens do catálogo;
  - desconto em % ou R$, divisão em parcelas e saldo restante;
  - **"Salvar no atendimento"** cria o atendimento da paciente já com o valor e os itens. Também funciona sem salvar nada.
- **Prontuário com 9 abas** (com Fotos): Dados pessoais, Anamnese, Atendimentos, Procedimentos, Financeiro, Agendamentos, Observações e Linha do tempo. A linha do tempo inclui agenda, atendimentos e pagamentos.
- **Dashboard**:
  - atendimentos do dia, faturamento do dia e do mês, valores pendentes e próximos agendamentos;
  - procedimentos recentes e anamneses pendentes;
  - atalhos para agenda, atendimento, financeiro e calculadora.
- **Visual todo branco**, com detalhes em malva.

> "Recebido" é sempre a soma dos pagamentos não estornados. Valor pendente **nunca** entra como recebido.

## Fotos de evolução e antes/depois

- Aba **Fotos** no prontuário: **tirar foto pela câmera** do celular ou **enviar da galeria** (no computador, abre o seletor de arquivos).
- Cada foto pode receber:
  - **atendimento/procedimento** vinculado;
  - **sessão** (Inicial, Sessão 1…, Final, Retorno);
  - **ângulo** (Frente, Perfis, 3/4, Detalhe);
  - data, legenda e observações.
- Galeria organizada **por data**, com filtro por procedimento. A tela cheia tem **carrossel** (arrastar para os lados) e **zoom** por pinça.
- **Antes e depois** grande na própria aba:
  - uma foto sobre a outra, com **divisória arrastável**;
  - "ANTES" e "DEPOIS" aparecem sobre a foto, com a data;
  - abre comparando a primeira foto com a mais recente; "Trocar fotos" escolhe outras;
  - "Tela cheia" mostra só a foto e a divisória.
- **Autorizações separadas**: (1) registro e armazenamento e (2) divulgação.
  - Sem a primeira, o banco e o storage **recusam** qualquer foto nova.
  - Sem a segunda, o comparador mostra "uso interno".
  - Toda alteração de autorização vira uma nova linha, com quem declarou e quem registrou.
- **Armazenamento**:
  - bucket **privado** `patient-photos`, acessado por URLs assinadas que valem 1 hora;
  - só a equipe envia e vê as fotos, e ninguém apaga pelo app;
  - para tirar uma foto da galeria, ela é **arquivada** com motivo.

> iOS: adicione em `ios/Runner/Info.plist` as chaves `NSCameraUsageDescription` e `NSPhotoLibraryUsageDescription` com um texto como "Para registrar as fotos de evolução das pacientes". Android e Web não precisam de configuração extra.

## Projeto já criado

- Supabase: projeto **clinica-estetica**, região São Paulo (`sa-east-1`), URL `https://inzzqqcicawfabnkowbo.supabase.co`. Banco completo aplicado, testado e revisado pelo Security Advisor.
- Banco sempre ativo: o workflow `.github/workflows/manter-banco-ativo.yml` chama o banco a cada 3 dias para o plano grátis não pausar (o GitHub desativa tarefas agendadas após 60 dias sem commits no repositório; qualquer atualização reativa).
- Site: o workflow `.github/workflows/publicar-site.yml` compila o app para Web e publica no **GitHub Pages** a cada push na `main`. Antes do primeiro uso, ative em *Settings → Pages → Source: GitHub Actions*.

## Setup

### 1. Supabase
1. Crie um projeto em supabase.com, de preferência na região **São Paulo (sa-east-1)**, por causa da LGPD.
2. **SQL Editor**: cole `supabase/setup_completo.sql` (ou rode as migrations 0001 a 0005, nesta ordem). Isso cria todas as tabelas, regras de acesso e o bucket privado `patient-photos`.
3. **Authentication → Sign In / Providers → Email**: **desative "Allow new users to sign up"**.
4. **Authentication → Users → Add user**: crie um usuário para cada pessoa da equipe e marque *Auto Confirm User*.
5. Ajuste o nome que aparece no histórico. Também dá para mudar no app, no menu da conta → "Alterar meu nome":
   ```sql
   update public.profiles set display_name = 'Ana Souza'
   where id = (select id from auth.users where email = 'ana@clinica.com');
   ```
6. Copie **Project URL** e **anon public key** (Settings → API).

> Recomendação: use **um login por pessoa**. O sistema funciona com um login compartilhado, mas aí o histórico registra sempre o mesmo nome como responsável.

> Para revogar um acesso sem apagar o histórico: `update profiles set active = false where id = '...'`.

### 2. Flutter (3.35 ou mais recente)
```bash
cd clinica_estetica
flutter create --org br.com.clinica --project-name clinica_estetica --platforms=android,ios,web .
flutter pub get
flutter test
flutter run \
  --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=eyJ... \
  --dart-define=CLINIC_NAME="Nome da Clínica"
```
O `flutter create .` só gera as pastas de plataforma que estão faltando. Ele não sobrescreve `lib/`.

Builds:
```bash
flutter build web --release --dart-define=...   # hospedar em Vercel/Netlify/Firebase Hosting
flutter build apk --release --dart-define=...
```

## Segurança (LGPD)

- **RLS em todas as tabelas**: só usuários em `profiles` com `active = true` leem ou gravam. O papel `anon` não tem nenhum privilégio.
- **Sem DELETE**: o app não apaga paciente, ficha, versão, observação nem evento.
- Tráfego em **TLS**. Banco e backups criptografados em repouso (AES-256) pelo Supabase.
- A chave `anon` pode ficar no app, porque quem protege os dados é o RLS. **Nunca** coloque a `service_role` no app.
- **Backups**: os planos pagos do Supabase têm backup diário; o PITR (Point-in-Time Recovery) é um add-on.
- O PDF sai com o rodapé "Documento confidencial — dados de saúde".

## Estrutura

```
supabase/migrations/0001_fase1.sql   banco, RLS, triggers, RPCs
lib/core/        env, tema, máscaras/validações, UI comum, acesso restrito
lib/data/        modelo fixo da anamnese, modelos, repositórios
lib/features/    auth, shell, dashboard, patients, anamnesis
test/            testes da anamnese, máscaras, calculadora, dinheiro e horários livres
supabase/tests/  scripts que testam as regras do banco (rodados em Postgres 16)
```

## Próximas fases

- **Próximo**: aba Documentos, relatórios em PDF e Excel e bloqueio por inatividade.
