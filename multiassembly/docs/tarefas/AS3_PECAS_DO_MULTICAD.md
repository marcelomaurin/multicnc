# AS3: peça do MultiCAD e placa do MakePCB na montagem

**1. Contexto.** A montagem só usa a biblioteca. O que a pessoa desenhou no MultiCAD não entra: é preciso imitar com caixas.

**2. Finalidade.** Montar o projeto de verdade, e não um boneco dele.

**3. Requisitos atendidos.** `MA-I01` a `MA-I06`; fase 2 do `TAREFA.md`.

**4. Entradas.** `.mcad` (núcleo em `multicad/src`), STL; `.mpcb`; `TAssemblyComponent.SourceRef`.

**5. Especificação.**

- Inserir `.mcad`: malha pelo núcleo do MultiCAD, com faces planas, furos e eixos como referências de união, usando o **nome estável da face**, e não o número do triângulo.
- Inserir `.stl`: malha, com faces planas e cilindros reconhecidos; avisa que não tem material nem unidade.
- Inserir `.mpcb`: placa com altura dos componentes e furos de fixação. Os conectores viram terminais elétricos.
- Guardar caminho **relativo**, SHA-256 e revisão. A malha fica dentro do `.massembly` só se a pessoa pedir "levar tudo junto".
- **A peça mudou:** faixa "O suporte mudou no MultiCAD. **Atualizar** / **Ver o que muda**". Face que sumiu deixa a união em aberto, com o nome dela.
- Massa e centro de massa vêm da peça.

**Interface.** Botão **Peça de arquivo…** ao lado da biblioteca; arrastar o arquivo para a janela também vale. Prévia no cursor e clique para soltar. **Abrir no MultiCAD** na peça escolhida. Ícone na lista diz a origem.

**Estados:** lendo; peça sem corpo; arquivo sumiu (mostra a última forma, em cinza, com **Procurar**); mudou; atualizada; união perdida.

**6. Interfaces.** MultiPhysics já lê `.massembly`: a malha entra em campo novo.

**7. Procedimento.** STL; `.mcad`; referência estável; mudança; placa.

**8. Decisões.** Núcleo do MultiCAD incluído pelo caminho das unidades, como o MultiPhysics faz com o do MultiAssembly.

**9. Proibido.** Copiar unidades. Atualizar sem a pessoa ver.

**10. Riscos.** `multicad_document.pas` precisa de UTF-8 ligado em programa sem janela (ver CAD0).

**11. Resultado esperado.** Inserção dos três tipos, com testes e capturas.

**12. Pronto quando.**

- o suporte de exemplo do MultiCAD entra com o volume certo, a 0,5%;
- unir pelo furo, mudar a peça de 80 para 100 mm e atualizar mantém a união;
- apagar o furo deixa a união em aberto, com aviso;
- mover a pasta do projeto inteira não quebra nada.

**13. Parar e perguntar.** Se o nome da face não for suficiente para achar a mesma face depois da mudança.

**14. Referências.** `multicad/docs/ARCHITECTURE.md`; `multiphysics_assembly_import.pas`.
