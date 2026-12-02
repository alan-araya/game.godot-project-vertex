# Origem dos assets e do código reaproveitado

| Item | Origem | Licença |
|---|---|---|
| `scripts/core/gpu_kit.gd`, `scripts/core/noise_field.gd`, `scripts/scene/orbit_camera.gd` | Project Dracarys (`D:\Godot Global\GodotFireDemo`), do mesmo autor; a câmera foi adaptada à escala do vilarejo | do autor |
| `shaders/compute/noise_gen.comp`, `clear2d.comp`, `clear3d.comp` | Project Dracarys | do autor |
| Kernels de pressão (`wind_divergence`, `wind_jacobi`, `wind_project`) e estrutura do raymarch (`volume_*`) | adaptados do Project Dracarys | do autor |
| `icon.svg` | ícone padrão do Godot | CC0 |
| Geometria do vilarejo, materiais, céu | gerados em código (`scripts/world/village.gd`, `scripts/scene/world_env.gd`) | do projeto |
| Árvores (4 espécies, malha e balanço) | geradas em código (`scripts/world/tree_builder.gd`, `shaders/spatial/tree.gdshader`, `bark.gdshader`) | do projeto |
| Materiais procedurais (ripas, telha, concreto, tijolo, madeira, janela, chão) e céu de tempestade | shaders do projeto (`shaders/spatial/*.gdshader`, `shaders/sky/storm_sky.gdshader`); usam só a textura de ruído gerada na partida | do projeto |
| Imagens em `docs/media/` | capturas do próprio simulador | do projeto |
| Áudio em `assets/audio/*.wav` (20 arquivos: rugido e ronco do tornado, vento, chuva, trovão, madeira, pancada, vidro, granizo) | sintetizado por `tools/gen_audio.py` (Python + NumPy: ruído moldado no domínio da frequência e senoides amortecidas, semente fixa); nenhuma gravação nem amostra de terceiros | do projeto |
| Chuva, granizo, raio, cabos | gerados em código (`scripts/fx/rain.gd` e os riscos em `shaders/compute/volume_composite.comp`, `lightning_bolt.gd`, `scripts/world/power_lines.gd` e os shaders `bolt`, `cable`); nenhuma textura | do projeto |
| Carro (malha de sedã), enfeites de móveis, lixeiras e fardos | gerados em código (`scripts/world/car_builder.gd`, `Village._furnish`); desenhados com `paint.gdshader` e `wood.gdshader` | do projeto |
| Kernel de pressão `wind_sor.comp` (SOR vermelho-preto, fase 5) e qualidade automática (`scripts/core/auto_quality.gd`) | escritos para o projeto | do projeto |

Para refazer o áudio: `python tools/gen_audio.py` (grava os `.wav` e imprime pico, RMS e espectro de
cada um) e depois `godot --path . --headless --import`. Os `.wav.import` dos cinco laços trazem
`edit/loop_mode=2` e `compress/mode=0`: não apague.

Nenhum asset de terceiros (textura, modelo, áudio) foi incluído até aqui. Ao incluir um, registre
nesta tabela a origem, a licença e a ferramenta usada.
