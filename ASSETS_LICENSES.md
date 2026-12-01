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

Nenhum asset de terceiros (textura, modelo, áudio) foi incluído até aqui. Ao incluir um, registre
nesta tabela a origem, a licença e a ferramenta usada.
