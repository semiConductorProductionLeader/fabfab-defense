// esbuild 가 FAB_SRC 경로를 alias 로 치환한다 (convert.sh 참조)
import { UNIT_DEFS } from 'fab/data/UnitDefs';
import { ENEMY_DEFS } from 'fab/data/EnemyDefs';
import { RECIPES } from 'fab/core/CombinationManager';
import { STAGE01 } from 'fab/data/stages/stage01';
import { SKILL_DEFS } from 'fab/data/Skills';

console.log(JSON.stringify({ units: UNIT_DEFS, enemies: ENEMY_DEFS, recipes: RECIPES, waves: STAGE01.waves, skills: SKILL_DEFS }));
