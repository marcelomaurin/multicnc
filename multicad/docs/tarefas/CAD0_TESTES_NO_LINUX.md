# CAD0: testes passando no Linux

**1. Contexto.** Em 27/12/2026, `test_multicad`, `test_sketch_tools` e `test_sketch_trim` falham no Linux ao gravar e reler o arquivo. O fluxo MultiCAD CI também está falhando.

**2. Finalidade.** Sem os testes passando, nenhuma mudança nova pode ser provada.

**3. Requisitos atendidos.** Regra "não afrouxe um teste", do `AGENTS.md`.

**4. Entradas.** Commit `27473cb` ou mais novo.

**5. Especificação.** Causa encontrada pelo Claude: num programa **sem janela**, no Linux, o Free Pascal não tem conversão de UTF-8 ligada. O `fpjson` relê "Peça1" com o "ç" codificado duas vezes, e a comparação dos dois textos falha. O aplicativo tem a conversão, ligada pela LCL. Num programa de teste com `cwstring` ou `LazUTF8`, a ida e volta sai idêntica.

Conserto: em cada teste de console que grava ou lê `.mcad`, no começo do `uses`:

```pascal
{$IFDEF UNIX}cwstring,{$ENDIF}
```

Quando houver `cthreads`, ele continua em primeiro. Provado numa cópia, com `-Facwstring`: os três testes passam, com e sem `LC_ALL=C.UTF-8`.

**Interface:** nenhuma mudança.

**6. Interfaces.** Nenhum formato muda.

**7. Procedimento.** Repetir a falha; aplicar; rodar os 15 testes; compilar os `.lpi` com `--ws=nogui`; ler o registro do MultiCAD CI e tratar o que sobrar.

**8. Decisões.** Não colocar `LazUTF8` em `multicad_document.pas`: foi tentado, os testes passam, mas os `.lpi` de console deixam de compilar, porque não usam o pacote do Lazarus.

**9. Proibido.** Tirar a comparação exata, tirar o acento dos nomes ou pular teste.

**10. Riscos.** `test_draft` aparece como aprovado sem o OpenCascade, mas foi **pulado**. Diga isso na entrega.

**11. Resultado esperado.** Os testes corrigidos e o fluxo MultiCAD CI aprovado.

**12. Pronto quando** 15 de 15 passam no Linux com `LC_ALL` vazio e com `C.UTF-8`, e o fluxo do GitHub fica verde, no Linux e no Windows.

**13. Parar e perguntar.** Se o fluxo falhar por outra causa que exija mudar o núcleo.

**14. Referências.** `multicad/src/core/multicad_document.pas` (`LoadFromJSON`).
