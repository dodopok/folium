# Folium

App de iOS, em SwiftUI, para cuidar da biblioteca de casa como quem joga um cozy game: cada livro tem uma lombada numa estante virtual igual à de verdade, e achar um livro é ver ele acender na prateleira.

## Abrir

1. Abra `Folium.xcodeproj` no Xcode 16 ou mais novo.
2. Em Signing & Capabilities, escolha o seu time.
3. Rode num iPhone com iOS 18 ou mais novo. No simulador tudo funciona, menos a câmera, e por isso toda captura também aceita uma foto da galeria.

Não há dependências externas.

## O que tem

- **Estante**: estantes A, B, C… com topo e prateleiras, lombadas em foto, capa de frente ou texto, livros deitados, enfeites e busca que acende o livro no lugar.
- **Caixa do Libib**: o CSV exportado do Libib entra por Jornada, Ajustes. Os livros chegam numa caixa e vão ganhando endereço, um a um ou uma prateleira de cada vez.
- **Cadastro**: prateleira inteira numa foto (com IA), uma lombada com ajuste dos quatro cantos, código de barras ou ISBN, e capa de gibi.
- **Raridades**: um gabinete com o motivo de cada exemplar ser raro.
- **Gibiteca**: álbum de figurinhas por coleção, com lista de caça para compartilhar.
- **Jornada**: folhas, nível da casa, missões da semana, selos e enfeites.
- **Siri e Atalhos**: "Onde está o livro no Folium".

## Inteligência artificial

As leituras com IA usam a API da Anthropic com a sua chave, guardada no Chaveiro do aparelho (Jornada, Ajustes). As fotos vão direto do aparelho para a Anthropic. Sem chave, o resto do app funciona igual: a lombada avulsa é lida no próprio aparelho com o Vision.

Esse desenho serve para uso pessoal. Para publicar na App Store, a chave teria de sair do app e ficar num servidor.

## O que ainda não tem

- Partilha da biblioteca pelo iCloud entre duas pessoas. O modelo de dados já foi escrito de um jeito compatível com o CloudKit.
- Widget.

## Dados pessoais

O acervo e as fotos da estante não ficam neste repositório. O `.gitignore` barra arquivos `.csv`.

## Pastas

- `Folium/`: o app. `Models`, `Services`, `Theme` e `Views`.
- `FoliumTests/`: testes do leitor de CSV, ISBN, editoras, busca e da montagem das chamadas à API.
- `design/`: as telas desenhadas antes do código.
