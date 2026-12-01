# Categoría en los cuentos gratuitos: plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** que el admin permita elegir categoría también en los cuentos gratuitos.
**Architecture:** solo interfaz del admin. Los datos, las reglas, las Functions y la app ya admiten un gratuito con categoría; las pruebas lo fijan.
**Tech Stack:** Flutter, `fake_cloud_firestore`, `flutter_test`.
**Spec:** `docs/superpowers/specs/2026-12-01-categoria-en-gratuitos-design.md`

## Global Constraints
- No tocar la app móvil, Cloud Functions ni las reglas de Firestore.
- «Sin categoría» sigue disponible. No desplegar sin preguntar a Juan.

## Review Focus
- Gratuito con categoría: sale en «Cuentos gratis» y en su categoría, para usuarios gratuitos y premium.
- Cambiar «Premium» en un borrador, en cualquier sentido: conserva `category_id`.

### Task 1: selector siempre visible
**Files:** `lib/admin/drafts/draft_workspace_page.dart`, `lib/admin/published/published_list_page.dart`, `test/shelf_builder_test.dart`, `test/admin/draft_premium_category_test.dart` (nuevo)

- [x] Pruebas de los dos puntos de Review Focus. Fijan un comportamiento que ya existe, así que deben pasar también antes del cambio.
- [x] Quitar la condición `isPremiumTale` que envuelve el selector en las dos páginas. La etiqueta «Premium» no cambia.
- [x] `flutter test` sin fallos nuevos y `flutter analyze lib/admin` sin avisos nuevos respecto a `main`.
- [ ] Commit, merge y push. Preguntar por el despliegue del admin.
