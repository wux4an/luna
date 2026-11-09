---
title: Reiniciar a cada salvamento
order: 10
---

# Reiniciar a cada salvamento

`luna run --watch` reinicia um script quando um arquivo que o script carregou muda. `luna test --watch` roda de novo os arquivos de teste afetados, do mesmo jeito. Use-os enquanto você altera o código, para que a saída sempre corresponda aos arquivos no disco.

## Reiniciar um script

Inicie o script com `--watch`:

```sh
luna run --watch app.lua
```

O luna roda o script e então espera. Quando você salva um arquivo que o script carregou, o luna roda o script de novo. Pressione `Ctrl-C` para parar o observador. Esta é uma sessão depois de um salvamento que altera `app.lua`:

```text
tick
── exited with code 0 · watching 1 file ──
── restarting: app.lua changed ──
tock
── exited with code 0 · watching 1 file ──
```

Se o script falhar, o luna imprime o erro e continua vigiando. Salve a correção, e o luna roda o script de novo.

## Rodar a entrada do projeto

Em um projeto, omita o arquivo. O luna roda a entrada definida em `[build] entry`, que é `src/main.lua` por padrão:

```sh
luna run --watch
```

O luna também reinicia o script quando o `Luna.toml` muda.

## Limpar a tela antes de cada execução

Adicione `--clear` para que cada execução comece com a tela vazia:

```sh
luna run --watch --clear
```

## Rodar os testes a cada salvamento

`luna test --watch` roda os arquivos de teste uma vez. Depois disso, roda de novo apenas os arquivos de teste que carregam um arquivo alterado, e os arquivos de teste que forem adicionados:

```sh
luna test --watch
```

Adicione `--clear` do mesmo jeito: `luna test --watch --clear`.

## O que pode dar errado

- Uma alteração em um arquivo que o script não carrega não reinicia o script. O luna vigia os módulos Lua que o script carrega com `require`, e os arquivos que [`@std.embed`] lê. Um arquivo que o script abre com [`@std.fs`] não é vigiado.
- Um arquivo de teste que não carrega um arquivo alterado não roda de novo.

## Veja também

- [Organizar e filtrar testes](tests.md): as opções de `luna test`.
- [Ler, escrever e vigiar arquivos](files.md): vigiar um diretório a partir do seu próprio código.
