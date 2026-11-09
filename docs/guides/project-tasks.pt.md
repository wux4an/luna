---
title: Execute as tarefas de um projeto
order: 80
---

# Execute as tarefas de um projeto

Um projeto repete alguns trabalhos: gerar um arquivo, verificar tudo antes de um commit, construir a versão final. Dê um nome a cada trabalho no `Luna.toml` e execute-o com `luna task <nome>`. O luna executa as tarefas uma de cada vez, sem shell, do mesmo jeito em todos os sistemas. Este guia mostra como declarar tarefas, juntá-las, passar argumentos a elas e ler uma falha.

## Declare uma tarefa

Uma tarefa é uma tabela dentro de `[tasks]`, e sua chave é o seu nome. Uma tarefa executa um arquivo Lua com `script`, ou o próprio luna com `luna`:

```toml
[tasks.gen]
desc = "Write build/version.txt"
script = "scripts/gen.lua"

[tasks.test]
desc = "Run the tests"
luna = ["test"]
```

`luna = ["test"]` executa `luna test`. `script = "scripts/gen.lua"` executa `luna run scripts/gen.lua`, a partir da raiz do projeto, então o script vê os mesmos módulos que o seu próprio `luna run`. Uma tarefa tem no máximo uma das chaves `script` e `luna`.

Execute `luna task` sem nome para listar as tarefas, em ordem alfabética. A lista mostra a `desc` de cada uma:

```sh
luna task
```

```text
gen   Write build/version.txt
test  Run the tests
```

Execute uma tarefa pelo nome:

```sh
luna task gen
```

```text
▸ gen
```

O luna imprime o cabeçalho `▸ gen` no stderr antes de cada tarefa. A tarefa usa a entrada e a saída do terminal. Um nome usa letras minúsculas e dígitos, com `_`, `:` e `-` depois do primeiro caractere, e no máximo 64 caracteres: `db:seed` e `gen-docs` são nomes válidos. Um `desc` é uma só linha de texto, sem caracteres de controle.

## Execute outras tarefas antes

`depends` lista as tarefas que rodam antes desta, na ordem escrita. Uma tarefa com apenas `depends` é um grupo: ela mesma não executa nada.

```toml
[tasks.check]
desc = "Generate, then test"
depends = ["gen", "test"]
```

Cada tarefa roda uma só vez, mesmo que várias dependam dela. Use `--dry-run` para ver a ordem sem executar nada:

```sh
luna task check --dry-run
```

```text
gen
test
check
```

Um grupo imprime o seu cabeçalho quando chega a sua vez, depois dos seus `depends`. No exemplo, `check` imprime o cabeçalho por último.

## Execute várias tarefas

Passe vários nomes para executá-los na ordem dada. Uma tarefa que já rodou na mesma chamada não roda de novo, então `luna task gen check` executa `gen` uma só vez:

```sh
luna task gen check
```

## Passe argumentos a uma tarefa

Coloque os argumentos depois de `--`. Eles vão para a única tarefa que você nomeou, nunca para os seus `depends`:

```sh
luna task gen -- --fast
```

Uma tarefa `script` os lê em `arg` e `...`. Uma tarefa `luna` os recebe depois dos seus próprios argumentos, então `luna task test -- --filter fs` executa `luna test --filter fs`. Os argumentos depois de `--` exigem exatamente um nome de tarefa (um nome repetido conta uma vez), e essa tarefa deve executar um `script` ou `luna`, não apenas agrupar outras. Caso contrário, o luna imprime um erro de uso e termina com `2`.

## Defina o ambiente

`env` adiciona variáveis ao ambiente da tarefa. O luna define `LUNA_TASK` com o nome da tarefa em cada tarefa, para que um script saiba como foi iniciado:

```toml
[tasks.release]
desc = "Binaries for two targets"
depends = ["check"]
luna = ["build", "-t", "linux/amd64", "-t", "linux/arm64"]
env = { DEMO_RELEASE = "1" }
```

Um script lê a variável com [`env.get`]:

```lua no-run
local env = require("@std.env")

print(env.get("LUNA_TASK")) --> "gen"
```

A tarefa também vê as variáveis do processo que iniciou `luna task`. Uma tarefa não pode executar um programa do sistema. Se um trabalho precisa de um, inicie-o a partir de um `script` com [`@std.process`]. O luna também define `LUNA_TASK_STACK` com as tarefas em execução, cada uma com a raiz do seu projeto, e `env` não pode alterá-la nem alterar `LUNA_TASK`. Uma tarefa que inicia `luna task` de novo não pode chegar a uma tarefa do mesmo projeto que já está em execução: o luna a recusa com `E1002` e mostra o caminho. Isso protege da recursão acidental, pelo luna e pelo `Luna.toml`; um script que apaga a variável (com `env` ou `clear_env` para o programa que inicia) fica por sua conta.

## Leia uma falha

A primeira tarefa que falha interrompe a execução. O luna imprime o erro `E1007` e termina com o código de saída da própria tarefa, então um script ou um job de CI vê o mesmo número:

```sh
luna task check
echo "exit code: $?"
```

```text
▸ gen
error[E1007]: task gen failed: exited with code 3
   = note: `luna --explain E1007`
exit code: 3
```

Uma tarefa morta por um sinal encerra a execução com `128` mais o número do sinal. Estes erros também têm um código:

| Código | Problema |
|---|---|
| `E1001` | Um nome não é uma tarefa. A mensagem sugere o nome mais próximo. |
| `E1002` | As tarefas dependem umas das outras em círculo. A mensagem mostra o círculo inteiro. É também o erro de uma tarefa que inicia `luna task` de novo e chegaria a uma tarefa que já está em execução. |
| `E1003` | `depends` nomeia uma tarefa que não existe. |
| `E1004` | O arquivo de `script` não existe quando a tarefa está prestes a rodar. |
| `E1005` | Uma tarefa tem `script` e `luna` ao mesmo tempo. |
| `E1006` | Uma tarefa não tem nada para executar nem `depends`. |
| `E1007` | Uma tarefa falhou. |
| `E1008` | Um nome não segue o padrão. |

O luna verifica toda a tabela `[tasks]` quando carrega o `Luna.toml`, para qualquer comando. Um erro de digitação em `depends` ou um círculo é um erro antes de qualquer tarefa rodar. Uma tarefa anterior pode criar um arquivo de `script`, então um arquivo que falta é um erro só quando a sua tarefa está prestes a rodar.

## Pare com Ctrl-C

Pressione Ctrl-C para parar uma tarefa. O luna envia o sinal à tarefa e a tudo o que ela iniciou, e as tarefas seguintes não rodam. `luna task` termina com o mesmo sinal, então um shell mostra o código de saída `130` para Ctrl-C. Uma tarefa pode ler o teclado ou mudar o modo do terminal: o luna lhe dá o terminal enquanto ela roda.

## Comece de um projeto novo

`luna init` escreve uma tarefa `check` com as partes `fmt`, `lint` e `test`. Execute `luna task check` antes de um commit para verificar o formato, os lints e os testes com um só comando.

## Veja também

- [Luna.toml](../reference/toml.md): as chaves de `[tasks]`, com seus tipos e regras.
- [O comando luna](../reference/cli.md): as opções de `luna task`.
- [Configure um projeto](config.md): as outras configurações do `Luna.toml`.
