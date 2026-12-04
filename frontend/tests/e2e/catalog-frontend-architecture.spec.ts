import { readFileSync } from "node:fs"
import path from "node:path"

import { expect, test } from "@playwright/test"

const catalogSource = path.resolve(import.meta.dirname, "../../src/features/catalog")

test("rendered Catalog panels delegate API mutations to the feature controller", () => {
  const renderedComponents = [
    "components/catalog-administration-controls.tsx",
    "components/catalog-master-data-panel.tsx",
    "components/catalog-modifier-panel.tsx",
    "components/catalog-commercial-panel.tsx",
  ]

  for (const relativePath of renderedComponents) {
    const source = readFileSync(path.join(catalogSource, relativePath), "utf8")
    expect(source, relativePath).not.toContain("catalogMutation")
    expect(source, relativePath).not.toContain("catalog-api")
  }

  const controller = readFileSync(
    path.join(catalogSource, "hooks/use-catalog-administration-mutations.ts"),
    "utf8"
  )
  expect(controller).toContain("catalogMutation")
  expect(controller).toContain("useCatalogAdministrationMutations")
})
