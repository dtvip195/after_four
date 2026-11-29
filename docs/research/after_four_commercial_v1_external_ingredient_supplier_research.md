# AFTER FOUR — Commercial V1 External Ingredient & Supplier Research

**Document status:** ACTIVE

**Research date:** 2026-11-24

**Scope:** Public external evidence for the 28 Owner-approved Commercial V1 Products and 52 priced Product/Variant combinations
**Governance state:** `EXTERNAL_RESEARCH_ONLY — NOT_ACTUAL_PURCHASE_COST — NOT_OWNER_APPROVED_BOM`

## 1. Executive summary

This review found usable public evidence from seven first-party ingredient-supplier sites: CloudMart, Hala Food, Kho Bách Phúc, Xuân Hà Food, Khởi Minh, Déli and Hân Hân Drinks. Two additional first-party packaging sources, Hunufa and Ly Giấy Việt Nam, were reviewed separately. CloudMart, Hala Food, Kho Bách Phúc, Xuân Hà Food and Hân Hân Drinks have a Da Nang or nearby first-party presence; Kho Bách Phúc explicitly states nationwide delivery and service to Central provinces, while Déli publishes a Da Nang-area branch and carrier/post delivery methods. None of the reviewed pages proves an AFTER FOUR-specific delivered price, stock reservation or delivery SLA to the first Branch in Hoi An.

The research captured 37 distinct ingredient SKUs relevant to the candidate menu. Thirty-six have an unambiguous displayed price; one Monin Lychee SKU has conflicting first-party/crawl prices and is therefore `UNVERIFIED` for exact current price. Packaging evidence comprises two independently identifiable priced SKUs, one priced configuration/service line and one historical/reference price range. The report also records five manufacturer recipe references. These records are useful for comparison and evidence-request preparation, but none is an invoice, accepted quotation or `ACTUAL_PURCHASE_COST`. No public source establishes AFTER FOUR's Recipe/BOM, serving quantity, yield, waste, approved substitute, packaging assignment, tax treatment or direct-cost allocation. Consequently, unit cost and gross margin remain uncalculable for all 28 Products.

Coverage is uneven: 11 Products have at least one exact priced-ingredient lead, two food Products have only conditional priced-component leads because buy-versus-make and Recipe remain unresolved, one has an exact ingredient specification without price, 10 have only ingredient-category or generic supplier leads, three have packaging-only evidence, and one has no usable research lead. Reference recipes overlap three of those Products and do not change their evidence class. Coffee beans, fresh fruit, dairy, yogurt, ham/cheese, bread, potatoes, frying oil and Product-specific packaging remain materially incomplete.

## 2. Method and evidence controls

- First-party supplier, manufacturer, product and recipe pages were preferred. Search snippets were not treated as evidence where a live page was available.
- All URLs were rechecked on 2026-11-24. Where a direct page was inaccessible, intermittently available or inconsistent with another first-party result, the limitation is recorded rather than treating the value as stable evidence. No supplier was contacted.
- Normalized unit prices are arithmetic comparisons only, computed only where the package quantity is explicit. They exclude delivery, discounts, tax adjustments, spoilage and conversion/yield loss.
- Stock status is recorded when visible. An out-of-stock listing remains market evidence, not procurement availability.
- Public recipe quantities are `REFERENCE_RECIPE`; they are not an AFTER FOUR Recipe/BOM and do not establish Product identity or commercial suitability.
- The canonical Commercial V1 prices, Products and Variants remain governed by [`after_four_real_menu_pricing_specification.md`](../architecture/after_four_real_menu_pricing_specification.md). This research does not amend them.

### 2.1 Evidence classifications

| Classification | Meaning in this report |
|---|---|
| `PUBLIC_LISTED_PRICE` | A first-party page displays a product, explicit package and price. It is not an accepted supplier price. |
| `PUBLIC_WHOLESALE_PRICE` | A first-party page explicitly identifies a wholesale/tier price. None of the ingredient pages reviewed provided a usable accepted wholesale price. |
| `HISTORICAL_REFERENCE_PRICE` | A dated or historical first-party price guide retained for context. It is not represented as a current public price or procurement evidence. |
| `PUBLIC_PRODUCT_SPECIFICATION` | A first-party page establishes product/category/package or supplier capability, but not a usable price. |
| `REFERENCE_RECIPE` | A manufacturer/professional source gives quantities or method. Never an AFTER FOUR BOM. |
| `SUPPLIER_QUOTE_NOT_OBTAINED` | The source offers the category or asks for contact/quotation, but no quotation was requested or received. |
| `OWNER_PROVIDED_EVIDENCE` | Reserved for evidence supplied by the Owner. No external finding was assigned this class. |
| `UNVERIFIED` | A relevant claim lacks enough first-party detail, currency or package specificity. |
| `MISSING` | The required evidence was not found. |

`PUBLIC_LISTED_PRICE` in this report means a public retail/listed comparison value unless the source explicitly states wholesale terms. A public listing is not an accepted supplier quotation. An accepted quotation would still remain distinct from `ACTUAL_PURCHASE_COST`, which requires actual procurement evidence. No record in this report is an accepted quotation or actual purchase cost.

## 3. Supplier landscape and geographic relevance

| Supplier | First-party location/evidence | Relevant categories | Public price usability | Hoi An / delivery finding | Classification |
|---|---|---|---|---|---|
| CloudMart | Da Nang; product pages show stores at 65 Mai Xuân Thưởng and 149 Đặng Dung | Syrup, puree/jam, tea, cocoa, dairy, consumables | Strong for many exact packages/prices; one Monin Lychee price is conflicting; general terms state website prices include VAT but exclude discounts, delivery and other costs | Page says free delivery after 24 hours but does not define geography; this is not proof of Hoi An coverage, cost, SLA or availability | `PUBLIC_LISTED_PRICE`; one `UNVERIFIED` price |
| Hala Food | Current home displays 49 Cần Giuộc, Da Nang; an older first-party page displays 52 Lý Triện | Powders, canned peach, jam/puree/sauce, syrup, dairy, tea/matcha | Weak: many category listings, few core prices with complete package detail | No Hoi An scope found; address conflict requires confirmation before use | `PUBLIC_PRODUCT_SPECIFICATION`, `UNVERIFIED` |
| Kho Bách Phúc | First-party introduction identifies Da Nang and Central-province service | Coffee, sugar, cocoa, fruit preparations, syrup, tea, dairy, consumables | Mostly “contact”; limited public prices lack sufficient package detail | Site states nationwide delivery and Central-province supply; delivered price/SLA still absent | `PUBLIC_PRODUCT_SPECIFICATION`, `SUPPLIER_QUOTE_NOT_OBTAINED` |
| Xuân Hà Food | 138 Kỳ Đồng, Thanh Khê, Da Nang on its first-party warning/contact content | Rich's bakery mixes, cream, cheese, chocolate, fruit filling | Product catalogue but no usable public prices | Local Da Nang candidate; Hoi An terms absent | `PUBLIC_PRODUCT_SPECIFICATION`, `SUPPLIER_QUOTE_NOT_OBTAINED` |
| Khởi Minh | Stores/legal footprint in southern Vietnam; public price list dated 2026-11-24 | Syrup, puree/jam, tea, cocoa/matcha, dairy, powders | Strong exact public package/retail-price comparison list; no accepted wholesale evidence | Remote delivery may be available, but Hoi An delivery, MOQ, SLA and landed price were not established | `PUBLIC_LISTED_PRICE` |
| Déli | Branch: 2 Đường số 3, KCN, Điện Bàn Đông, Da Nang; first-party contact page | Beverage ingredients and F&B solutions | No usable public SKU/price captured | Publishes free delivery to carrier and Viettel Post fee confirmation; Hoi An delivered terms absent | `PUBLIC_PRODUCT_SPECIFICATION`, `SUPPLIER_QUOTE_NOT_OBTAINED` |
| Hân Hân Drinks | 101 Trần Văn Giàu, Hòa Xuân, Da Nang | Beverage powders, dairy/cheese, tea, syrups, canned peach | Catalogue evidence; public price currency/stock not sufficiently stable for costing | Local candidate; Hoi An terms absent | `PUBLIC_PRODUCT_SPECIFICATION`, `SUPPLIER_QUOTE_NOT_OBTAINED` |

## 4. Public ingredient price comparison

Prices are VND as displayed on 2026-11-24. “Normalized” is a mathematical comparison, not a cost conversion for a Recipe.

| Ingredient family | Supplier / exact listing | Package | Listed price | Auditable normalization | Availability/note | Source | Evidence |
|---|---|---:|---:|---:|---|---|---|
| Peach puree | CloudMart — Monin Peach Puree | 1 L | 367,000 | 367,000 / 1 L = 367,000/L | In stock | SRC-04 | `PUBLIC_LISTED_PRICE` |
| Peach jam | CloudMart — Andros Chunky Peach | 1 kg | 178,000 | 178,000 / 1 kg = 178,000/kg | Listed stock 5; direct fetch intermittent | SRC-06 | `PUBLIC_LISTED_PRICE` |
| Peach syrup | CloudMart — Maulin Peach | 2.5 kg | 215,000 | 215,000 / 2.5 kg = 86,000/kg | Listed stock 14 | SRC-05 | `PUBLIC_LISTED_PRICE` |
| Peach syrup | CloudMart — LongBeach Peach | 740 ml | 103,991 | 103,991 / 0.740 L = 140,528/L, rounded | Out of stock; page describes one 740 ml bottle and a 12-bottle carton | SRC-10 | `PUBLIC_LISTED_PRICE` |
| Peach syrup | CloudMart — Torani Peach | 750 ml | 214,500 | 214,500 / 0.750 L = 286,000/L | Listed stock 38 | SRC-08 | `PUBLIC_LISTED_PRICE` |
| Peach/honey syrup | CloudMart — Boduo Honey Peach | 2 L | 150,000 | 150,000 / 2 L = 75,000/L | Out of stock; direct fetch intermittent | SRC-09 | `PUBLIC_LISTED_PRICE` |
| Peach concentrate | Khởi Minh — SAN Peach | 1 kg | 135,000 | 135,000 / 1 kg = 135,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Lychee puree | CloudMart — Monin Lychee Puree | 1 L | 417,204 in crawl; 424,000 in first-party fetch | Not normalized because the exact current price conflicts | Out of stock; exact price unresolved | SRC-07 | `UNVERIFIED` |
| Lychee jam | CloudMart — Andros Lychee & Rose | 1 kg | 203,000 | 203,000 / 1 kg = 203,000/kg | Category listing | SRC-02 | `PUBLIC_LISTED_PRICE` |
| Lychee jam | CloudMart — Boduo Lychee | 1 kg | 155,000 | 155,000 / 1 kg = 155,000/kg | Category listing | SRC-02 | `PUBLIC_LISTED_PRICE` |
| Lychee concentrate | Khởi Minh — SAN Lychee | 1 kg | 140,000 | 140,000 / 1 kg = 140,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Passionfruit puree | CloudMart — Monin Passionfruit Puree | 1 L | 385,350 | 385,350 / 1 L = 385,350/L | Category listing | SRC-01 | `PUBLIC_LISTED_PRICE` |
| Passionfruit jam | CloudMart — Boduo Passionfruit | 1 kg | 150,000 | 150,000 / 1 kg = 150,000/kg | Category listing | SRC-02 | `PUBLIC_LISTED_PRICE` |
| Passionfruit concentrate | Khởi Minh — SAN Passionfruit | 1 kg | 140,000 | 140,000 / 1 kg = 140,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Mango jam/smoothie | CloudMart — Andros Mango | 1 kg | 183,000 | 183,000 / 1 kg = 183,000/kg | Category listing; direct product page not separately captured | SRC-02 | `PUBLIC_LISTED_PRICE` |
| Mango smoothie | Khởi Minh — Pomona Mango | 2 kg | 456,000 | 456,000 / 2 kg = 228,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Mango concentrate | Khởi Minh — SAN Mango | 1 kg | 135,000 | 135,000 / 1 kg = 135,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Strawberry jam/smoothie | CloudMart — Andros Strawberry | 1 kg | 193,000 | 193,000 / 1 kg = 193,000/kg | Category listing | SRC-02 | `PUBLIC_LISTED_PRICE` |
| Strawberry smoothie | Khởi Minh — Pomona Strawberry | 2 kg | 456,000 | 456,000 / 2 kg = 228,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | Khởi Minh — Pomona Passionfruit | 1 L | 281,000 | 281,000 / 1 L = 281,000/L | Separate retail listing | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | Khởi Minh — Pomona Lemon | 1 L | 281,000 | 281,000 / 1 L = 281,000/L | Separate retail listing | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | Khởi Minh — Pomona Strawberry | 1 L | 281,000 | 281,000 / 1 L = 281,000/L | Separate retail listing | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | Khởi Minh — Pomona Peach | 1 L | 281,000 | 281,000 / 1 L = 281,000/L | Separate retail listing | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | Khởi Minh — Pomona Lychee | 1 L | 281,000 | 281,000 / 1 L = 281,000/L | Separate retail listing | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | CloudMart — DaVinci European Strawberry | 750 ml | 195,000 | 195,000 / 0.750 L = 260,000/L | Separate SKU/category listing | SRC-01 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | CloudMart — DaVinci Fragrant Lychee | 750 ml | 195,000 | 195,000 / 0.750 L = 260,000/L | Separate SKU/category listing | SRC-01 | `PUBLIC_LISTED_PRICE` |
| Fruit syrup | CloudMart — DaVinci Majestic Mango | 750 ml | 195,000 | 195,000 / 0.750 L = 260,000/L | Separate SKU/category listing | SRC-01 | `PUBLIC_LISTED_PRICE` |
| Black tea | CloudMart — Vinsaf whole-leaf black tea | 500 g | 80,000 | 80,000 / 0.500 kg = 160,000/kg | Category listing | SRC-03 | `PUBLIC_LISTED_PRICE` |
| Black tea | CloudMart — WAO whole-leaf black tea | 500 g | 85,000 | 85,000 / 0.500 kg = 170,000/kg | Category listing | SRC-03 | `PUBLIC_LISTED_PRICE` |
| Black tea | CloudMart — Black Tea No. 9 | 500 g | 60,000 | 60,000 / 0.500 kg = 120,000/kg | Category listing | SRC-03 | `PUBLIC_LISTED_PRICE` |
| Black tea | CloudMart — Lộc Phát black tea | 1 kg | 170,000 | 170,000 / 1 kg = 170,000/kg | Category listing | SRC-03 | `PUBLIC_LISTED_PRICE` |
| Jasmine tea | Khởi Minh — BKB jasmine tea | 400 g | 65,000 | 65,000 / 0.400 kg = 162,500/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Matcha powder | Khởi Minh — Pomona matcha green tea powder | 800 g | 424,000 | 424,000 / 0.800 kg = 530,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Cocoa powder | Khởi Minh — UPDELI pure cocoa powder | 500 g | 170,000 | 170,000 / 0.500 kg = 340,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |
| Cocoa powder | CloudMart — Premier Win cocoa powder | 250 g | 160,000 | 160,000 / 0.250 kg = 640,000/kg | Exact product page; in stock | SRC-31 | `PUBLIC_LISTED_PRICE` |
| Butter | CloudMart — President unsalted butter | 250 g | 80,000 sale; 88,000 regular | Sale: 80,000 / 0.250 kg = 320,000/kg; regular: 88,000 / 0.250 kg = 352,000/kg | In stock; sale and regular values kept separate | SRC-32 | `PUBLIC_LISTED_PRICE` |
| Yogurt powder | Khởi Minh — Pomona yogurt powder | 1 kg | 313,000 | 313,000 / 1 kg = 313,000/kg | Retail price list dated 2026-11-24 | SRC-11 | `PUBLIC_LISTED_PRICE` |

These listings do not establish fresh-fruit equivalence, usable solids, dilution ratio, approved brand/substitute, purchase tax, delivery cost or yield. Puree, jam, concentrate and syrup are not interchangeable unless an Owner-approved Recipe says so.

## 5. Packaging evidence

| Candidate packaging | First-party specification | Public price | Source | Evidence identity and scope limitation | Evidence |
|---|---|---:|---|---|---|
| Hunufa PET cup | 700 ml / 24 oz, rim 98 mm, 1,000 cups/carton | 226/cup | SRC-22 | Exact product SKU; page says website price is referential/quantity-dependent. Lid, Hoi An delivery, Variant suitability and landed cost are not established. | `PUBLIC_LISTED_PRICE` |
| Hunufa printed PP cup | 500 ml, tier table shown | 585 down to 565/cup depending on tier | SRC-23 | Priced print configuration/service line, not an independently identified SKU. Tier quantities, setup and lid pairing require confirmation; not assigned to S/M/L. | `PUBLIC_LISTED_PRICE` |
| Ly Giấy Việt Nam printed paper cup | 16 oz / 480 ml, PE-coated paper, product code LGIS-16OZ | 950/cup | SRC-24 | Exact product SKU shown in stock. Shipping, lid and applicability to hot/cold Product are not established. | `PUBLIC_LISTED_PRICE` |
| Ly Giấy Việt Nam takeaway paper cup range | 16 oz / 480 ml | 710–1,246/cup depending on quantity/design | SRC-25 | Historical 2024 quantity/design-dependent reference guide, not a current price, distinct exact SKU or accepted quotation. | `HISTORICAL_REFERENCE_PRICE` |
| Dine-in glassware/crockery | No Product/Variant-specific evidence found | — | — | Reuse life, breakage, washing and allocation absent | `MISSING` |
| Food takeaway packaging | No Product-specific croissant/cake/sandwich/fries package evidence found | — | — | Dimensions, grease barrier, cutlery, bag and delivery fit absent | `MISSING` |

Only two rows above are independently identifiable exact priced packaging SKUs. The other priced records are a configuration/service line and a historical/reference range. No reviewed evidence maps any package to any of the 52 priced combinations. Dine-in and takeaway packaging must remain distinct costing lines where applicable.

## 6. Reference recipe catalogue

| Reference | Exact public formulation | Method / yield evidence | Source | Limitation | Evidence |
|---|---|---|---|---|---|
| Torani Strawberry Diamond Smoothie | 1/2 cup plant-based yogurt; 1/4–1/2 cup oat milk; 2 tbsp Puremade Diamond syrup; 2 cups frozen strawberries; 2–3 tbsp popping boba; optional 1 tbsp strawberry jam | Source states one serving and instructs blending, adding milk as needed, optional jam on the glass and 2 tbsp boba in the glass; the ingredient list itself gives a 2–3 tbsp boba range | SRC-26 | Different ingredients and Product identity; not an AFTER FOUR Sinh tố dâu Recipe | `REFERENCE_RECIPE` |
| Torani Frozen Strawberry Nebula Lemonade | 5 oz lemonade smoothie mix; 1 oz strawberry syrup; 16 oz ice; butterfly-pea flower tea, quantity not stated as a finished-volume measure | Blend mix, syrup and ice; spoon tea on top. Tea sub-recipe: brew 1 oz leaves in 8 oz hot water for 10 minutes and strain. No explicit serving count found. | SRC-27 | Promotional recipe; not mapped to a Commercial V1 Product | `REFERENCE_RECIPE` |
| Torani Shaken Lychee Palmer | 1 oz lychee syrup; 4 oz chilled green tea; 4 oz lemonade; splash coconut milk | Q2-2021 campaign PDF provides the preparation reference but no explicit serving/yield statement | SRC-28 | Not an approved Trà vải Recipe | `REFERENCE_RECIPE` |
| Torani Shaken Lychee Lemonade Splash | 1 oz lychee syrup; 4 oz lemonade; 4 oz chilled green tea; mint | Q2-2021 campaign PDF provides the preparation reference but no explicit serving/yield statement | SRC-28 | Not an approved Trà vải Recipe | `REFERENCE_RECIPE` |
| Torani Mango Agua | 1/2 oz mango syrup; 1/2 oz mango smoothie mix; 8 oz filtered water | Q2-2021 campaign PDF lists ingredients/garnish but no preparation method or explicit serving/yield statement | SRC-28 | Not an approved Sinh tố xoài Recipe; manufacturer promotional source | `REFERENCE_RECIPE` |

The Torani summer recipes are from a 2021 manufacturer campaign PDF and are historical reference formulations. They do not establish current ingredient availability, local serving standards or Vietnamese regulatory treatment.

## 7. Twenty-eight Product research matrix

“Candidate evidence” identifies research leads only. Every evidence class in this matrix is a candidate external-evidence class, not a BOM, substitute approval or Ingredient allocation. For food Products, an ingredient or bakery-category lead does not decide whether AFTER FOUR buys a finished Product, uses a pre-prepared Product or prepares it in-house. For beverages, a listed syrup, puree, tea or powder is not evidence that AFTER FOUR uses it in the Product.

| # | Product | Approved costing Variant(s) | Candidate external evidence found | Critical missing evidence | Evidence class |
|---:|---|---|---|---|---|
| 1 | Cà phê đen | Một cỡ | CloudMart/Bách Phúc list coffee as a category | Bean/roast, dose, extraction yield, water/ice, exact SKU/price, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 2 | Cà phê sữa | Một cỡ | Coffee and dairy categories at local suppliers | Coffee dose, milk identity/quantity, yield, exact prices, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 3 | Bạc xỉu | Một cỡ | Dairy/coffee supplier categories | Recipe ratio, brands, dose, yield, exact prices, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 4 | Cà phê muối | Một cỡ | Coffee/dairy categories | Salt-cream recipe, coffee dose, exact ingredients/prices, yield, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 5 | Cà phê dừa | Một cỡ | CloudMart carries a coconut-milk category | Coffee/coconut identities and quantities, yield, exact prices, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 6 | Latte | Một cỡ | Coffee/dairy categories | Espresso/milk quantities, exact milk SKU/price, yield, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 7 | Trà đào cam sả | S/M/L | Multiple exact peach purees/jams/syrups and priced tea SKUs | Approved peach form, tea, orange/lemongrass, quantities for each size, yield, packaging | `EXACT_PRICED_INGREDIENT_LEAD` |
| 8 | Trà vải | S/M/L | Exact lychee ingredient listings and tea prices; two reference recipes | Approved lychee form, tea, quantities for each size, yield, packaging | `EXACT_PRICED_INGREDIENT_LEAD`; overlapping `REFERENCE_RECIPE` |
| 9 | Trà chanh | S/M/L | Exact priced tea SKUs | Lemon source/price, tea and sugar quantities for each size, yield, packaging | `EXACT_PRICED_INGREDIENT_LEAD` |
| 10 | Trà tắc mật ong | S/M/L | Exact priced tea SKUs plus generic honey-flavoured-syrup category evidence | Fresh kumquat/honey identity and price, quantities for each size, yield, packaging | `EXACT_PRICED_INGREDIENT_LEAD` |
| 11 | Trà chanh dây | S/M/L | Exact passionfruit puree/jam/concentrate and tea listings | Approved passionfruit form, quantities for each size, yield, packaging | `EXACT_PRICED_INGREDIENT_LEAD` |
| 12 | Nước chanh | S/M/L | Packaging candidates only | Fresh lemon, sugar/water quantities, juice yield/waste and package assignment for each size | `PACKAGING_ONLY` |
| 13 | Chanh dây đá | S/M/L | Multiple exact priced passionfruit listings | Approved form, quantities for each size, dilution/yield/waste, packaging | `EXACT_PRICED_INGREDIENT_LEAD` |
| 14 | Cam ép | S/M/L | Packaging candidates only | Orange grade/price, juice yield, waste, quantities and package assignment for each size | `PACKAGING_ONLY` |
| 15 | Soda chanh | S/M/L | Packaging candidates only | Soda and lemon SKUs/prices, quantities for each size, carbonation loss, package assignment | `PACKAGING_ONLY` |
| 16 | Bơ xay dừa non | S/M/L | Generic coconut category and packaging candidates | Avocado/coconut identities, quantities for each size, fresh-price evidence, yield/waste, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 17 | Sinh tố xoài | S/M/L | Exact Andros/Pomona mango and SAN listings; Mango Agua reference | Approved mango form, dairy/sugar/ice quantities for each size, yield, packaging | `EXACT_PRICED_INGREDIENT_LEAD`; overlapping `REFERENCE_RECIPE` |
| 18 | Sinh tố dâu | S/M/L | Exact Andros/Pomona strawberry listings; manufacturer smoothie reference | Approved strawberry form, quantities for each size, yield, dairy and packaging | `EXACT_PRICED_INGREDIENT_LEAD`; overlapping `REFERENCE_RECIPE` |
| 19 | Cà phê dừa đá xay | Một cỡ | Coffee/coconut supplier categories | Recipe, quantities, blender yield/loss, exact prices, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 20 | Matcha latte | Một cỡ | Exact Pomona matcha 800 g listing and dairy categories | Approved matcha/milk, quantities, yield, hot/iced packaging | `EXACT_PRICED_INGREDIENT_LEAD` |
| 21 | Cacao sữa | Một cỡ | Two exact public cocoa listings and dairy categories | Approved cocoa/milk, quantities, yield, hot/iced packaging | `EXACT_PRICED_INGREDIENT_LEAD` |
| 22 | Sữa chua trái cây | Một cỡ | Exact Pomona yogurt-powder and fruit-preparation listings | Whether fresh yogurt/powder, approved fruit form, quantities/yield, container | `EXACT_PRICED_INGREDIENT_LEAD` |
| 23 | Bánh croissant | Một phần | Public butter price plus generic Xuân Hà baking/cream categories; neither source establishes that AFTER FOUR makes the Croissant or uses this butter | Buy-versus-make, recipe or finished SKU, serving yield, all applicable prices, packaging | `CONDITIONAL_PRICED_COMPONENT_LEAD — BUY_VS_MAKE/RECIPE_UNRESOLVED` |
| 24 | Cheesecake | Một phần | Xuân Hà Rich's cheesecake/baking categories | Recipe or finished SKU, portion yield, exact cold-chain price, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 25 | Brownie chocolate | Một phần | Public cocoa/butter prices plus Xuân Hà chocolate/baking categories; none establishes that AFTER FOUR makes the Brownie or uses those SKUs | Buy-versus-make, recipe or finished SKU, portion yield, all applicable prices, packaging | `CONDITIONAL_PRICED_COMPONENT_LEAD — BUY_VS_MAKE/RECIPE_UNRESOLVED` |
| 26 | Muffin | Một cái | Xuân Hà identifies Rich's chocolate/vanilla muffin mixes without a usable public price | Approved flavour/recipe or finished SKU, batch yield, price, packaging | `EXACT_INGREDIENT_SPECIFICATION_NO_PRICE` |
| 27 | Sandwich jambon phô mai | Một phần | Local suppliers list dairy/cheese categories | Bread, ham, cheese identities/quantities/prices, prep loss, packaging | `INGREDIENT_CATEGORY_OR_GENERIC_LEAD` |
| 28 | Khoai tây chiên | Một phần | No qualified Product-specific public input found | Potato/frozen SKU, oil allocation, portion, fryer yield/waste, packaging | `MISSING` |

The evidence classes above are mutually exclusive for counting purposes. Exact listings remain research leads only: they do not establish an approved ingredient or imply that one package or quantity covers S/M/L.

## 8. Ingredient, recipe and cost gaps

### 8.1 Shared ingredient gaps

- Coffee: approved bean/blend, roast, package, supplier, delivered price and extraction dose/yield.
- Fresh produce: lemon, kumquat, orange, passionfruit, avocado, young coconut, mango and strawberry grade, seasonality, purchase unit, delivered price and usable yield.
- Dairy: fresh milk, condensed milk, yogurt, cream and cheese identities, package, price, cold-chain and expiry loss.
- Staples: sugar, honey, soda water, salt, frying oil and ice/water direct-cost treatment.
- Food: bread, ham, cheese, potatoes/frozen fries and finished-versus-house-made bakery decision.

### 8.2 Recipe/BOM gaps

- All 52 priced combinations lack an approved ingredient line, recipe quantity and recipe unit.
- S/M/L scaling and cup fill/ice rules are absent.
- Batch recipes, batch yield and allocation are absent.
- Approved substitutes and substitution controls are absent.

### 8.3 Supplier-price gaps

- No accepted quotation, invoice or purchase order was found.
- VAT/invoice inclusion is generally unstated on listing pages. CloudMart is the documented exception: its general transaction terms state that website prices include VAT but exclude discounts, delivery and other costs; this still does not establish an AFTER FOUR landed price or invoice.
- MOQ, wholesale tiers, delivery charge, payment terms, validity and Hoi An landed price remain unknown.
- Promotional and out-of-stock prices require revalidation before evidence collection.

### 8.4 Yield, waste and packaging gaps

- No preparation yield or unavoidable waste rate is evidenced.
- No fresh-fruit usable-yield test is evidenced.
- No opening/expiry loss, batch carry-over or oil-use allocation is evidenced.
- No Product/Variant-to-cup/lid/container mapping exists; dine-in reusable serviceware and takeaway packaging remain separate missing evidence.

## 9. Hoi An procurement opportunities and constraints

1. **Best local comparison opportunity:** CloudMart plus at least one of Hala, Bách Phúc, Xuân Hà or Hân Hân can support a Da Nang-area shortlist without assuming national listings are locally economical.
2. **Best public price benchmark:** CloudMart and Khởi Minh publish the broadest exact package/price data. Khởi Minh is useful as a national comparison, not proof of Hoi An landed cost.
3. **Closest logistics lead:** Déli publishes a Điện Bàn Đông/Da Nang branch and carrier/post methods; no order, inquiry or disclosure is authorized by this report.
4. **Food/bakery lead:** Xuân Hà publishes relevant Rich's mixes and baking ingredients, but actual Product suitability and pricing require evidence not public on the reviewed pages.
5. **Main constraint:** no source combines approved recipe, current stock, accepted commercial price, tax, delivery to the first Branch and effective date. Those must be collected as separate evidence fields.

## 10. Recommended evidence-collection sequence

1. Owner/culinary input: freeze a Recipe/BOM candidate for each Product/Variant, including quantity, unit, batch yield, waste and approved substitute policy.
2. Packaging input: assign dine-in and takeaway packaging to each priced combination, including cup/lid/food container and per-order secondary packaging.
3. Quote preparation: use this report only to build a bounded SKU shortlist; request comparable delivered quotations only after separate authorization.
4. Evidence capture: record supplier, exact SKU/package, quote/invoice reference, price, tax statement, delivery, discount, evidence/effective dates and verification status in the canonical costing CSV.
5. Controlled calculation: calculate unit cost only when every required line has an evidenced recipe quantity, purchase-unit conversion, price, yield/waste and packaging allocation.
6. Commercial review: compare evidenced unit cost with V1 selling price; do not publish Price or claim margin until the unresolved governance boundaries are closed.

## 11. Limitations and governance boundaries

- No supplier was contacted; no quotation, sample, purchase, reservation or professional advice was obtained.
- Website prices can change and may exclude delivery, tax or quantity conditions. The access date is not a supplier price-validity commitment.
- Current source limitations include: an internally conflicting Monin Lychee price; intermittent direct access to the Andros Peach and Boduo Honey Peach pages despite first-party category/search corroboration; an intermittently inaccessible Khởi Minh fruit-category page with the dated price list still available; a Déli page that was not consistently retrievable; historical recipe/reference-price material; and an unresolved Hala address conflict. These are evidence limitations, not a stable numeric defect tally.
- Product-page claims were not independently laboratory-tested or authenticated.
- No external listing is an approved Ingredient, substitute, Recipe, direct-cost classification or procurement decision.
- No unit cost or gross margin is reliable for any Product/Variant at this stage.
- This report does not alter the 28 Products, 52 priced combinations, prices, channel scope, first-Branch/Price-Version scope, `CORE-OD-18`, `ODB-CAT-07`, tax/rounding decisions or any Gate/implementation status.
- No application code, schema, migration, seed, database, runtime configuration, external disclosure or contact authorization is created.

## 12. Complete source register

All sources were accessed 2026-11-24 unless otherwise stated.

| ID | Source | Relevant evidence | Currency/caveat |
|---|---|---|---|
| SRC-01 | [CloudMart beverage ingredients](https://cloudmart.vn/nguyen-lieu-pha-che/) | Categories, selected packages/prices, delivery-after-24h statement | Geography of free delivery not stated |
| SRC-02 | [CloudMart fruit preparations](https://cloudmart.vn/sinh-to-mut-purre/) | Andros/Boduo/Monin fruit listings | Category inventory changes |
| SRC-03 | [CloudMart tea](https://cloudmart.vn/tra-cac-loai/) | Tea packages and public prices | Category inventory changes |
| SRC-04 | [CloudMart Monin Peach Puree](https://cloudmart.vn/san-pham/puree-monin-peach-dao-1l/) | 1 L, 367,000; store details | No accepted quote |
| SRC-05 | [CloudMart Maulin Peach Syrup](https://cloudmart.vn/san-pham/syrup-maulin-peach-dao-2-5kg/) | 2.5 kg, 215,000, stock display of 14 | Stock is point-in-time |
| SRC-06 | [CloudMart Andros Chunky Peach](https://cloudmart.vn/san-pham/mut-andros-chunky-peach-dao-1kg-goi/) | 1 kg, 178,000, stock display | Stock is point-in-time |
| SRC-07 | [CloudMart Monin Lychee Puree](https://cloudmart.vn/san-pham/puree-monin-lychee-vai-1l/) | 1 L; 417,204 in crawl versus 424,000 in first-party fetch | Displayed out of stock; exact price `UNVERIFIED` |
| SRC-08 | [CloudMart Torani Peach Syrup](https://cloudmart.vn/san-pham/syrup-torani-peach-dao-750ml/) | 750 ml, 214,500, stock display of 38 | Stock is point-in-time |
| SRC-09 | [CloudMart Boduo Honey Peach Syrup](https://cloudmart.vn/san-pham/syrup-boduo-vi-mat-ong-dao-2l/) | 2 L, 150,000 | Displayed out of stock |
| SRC-10 | [CloudMart LongBeach Peach Syrup](https://cloudmart.vn/san-pham/syrup-longbeach-dao-peach-740ml-12chai-thung-chai/) | 740 ml bottle, 103,991, 12-bottle carton specification | Displayed out of stock; price point-in-time |
| SRC-11 | [Khởi Minh public price list](https://phachekhoiminh.vn/bang-gia) | Price list explicitly updated 2026-11-24; packages and retail prices | Hoi An landed price absent |
| SRC-12 | [Khởi Minh fruit preparations](https://phachekhoiminh.vn/danh-muc/sinh-to-mut-puree) | Good Heart/Pomona fruit listings | Page access intermittently unavailable; price-list corroboration used |
| SRC-13 | [Khởi Minh syrup category](https://phachekhoiminh.vn/danh-muc/siro-nuoc-duong) | SAN concentrates and syrups | Retail listing only |
| SRC-14 | [Khởi Minh tea/coffee category](https://phachekhoiminh.vn/danh-muc/tra-ca-phe) | Tea/matcha/cocoa package candidates | Some products require quotation |
| SRC-15 | [Hala Food](https://nguyenlieuhala.com/) | Da Nang address and product categories | Address differs from older first-party page; verify before procurement |
| SRC-16 | [Hala Food older introduction](https://www.nguyenlieuhala.com/nguyen-lieu-pha-che-hala-food.html) | Historical address/category context | Potentially stale |
| SRC-17 | [Kho Bách Phúc introduction](https://khophachedanang.com/gioi-thieu/gioi-thieu) | Da Nang/Central-province scope, nationwide delivery, categories | Mostly quote-required |
| SRC-18 | [Xuân Hà Food](https://xuanhafood.com.vn/) | Rich's bakery mixes, cream, chocolate and fillings | No usable public prices found |
| SRC-19 | [Xuân Hà official anti-fraud/contact notice](https://xuanhafood.com.vn/canh-bao-trang-website-gia-mao-lua-dao-ban-hang-duoi-ten-thuong-hieu-cua-chung-toi-banh-mien-trung/) | First-party business/address context | Not a price source |
| SRC-20 | [Déli contact and delivery](https://shop.deli-fnb.vn/vi/lien-he/) | Da Nang-area branch; carrier and Viettel Post methods | No SKU price or Hoi An delivered terms |
| SRC-21 | [Hân Hân Drinks introduction](https://nguyenlieuphachedanang.com/gioi-thieu/) | Da Nang location and ingredient categories | No accepted quote |
| SRC-22 | [Hunufa PET 700 ml cup](https://hunufa.vn/ly-nhua-pet-700ml) | 700 ml/24 oz, 1,000/carton, 226/cup | Website price is referential/quantity-dependent; lid and delivery excluded |
| SRC-23 | [Hunufa printed plastic-cup pricing](https://hunufa.vn/in-ly-nhua-in-coc-nhua?language=vie) | Size/tier configuration price table | Configuration/service line rather than exact SKU; website prices are referential/quantity-dependent |
| SRC-24 | [Ly Giấy Việt Nam 16 oz printed cup](https://lygiayvietnam.vn/ly-giay-to-giay/ly-coc-giay-in-san-thiet-ke-16oz-480ml.html) | 480 ml specification, 950/cup | Shipping/lid excluded |
| SRC-25 | [Ly Giấy Việt Nam takeaway cup price guide](https://lygiayvietnam.vn/bang-gia-ly-giay-cafe-take-away-2021-341.html) | Historical 2024 guide: 16 oz range 710–1,246/cup; invoice statement | `HISTORICAL_REFERENCE_PRICE`; quantity/design-dependent and not a current exact SKU price |
| SRC-26 | [Torani Strawberry Diamond Smoothie](https://www.torani.com/strawberry-diamond-smoothie.html) | Manufacturer recipe quantities/method | Promotional reference, not BOM |
| SRC-27 | [Torani Frozen Strawberry Nebula Lemonade](https://www.torani.com/frozen-strawberry-nebula-lemonade.html) | Manufacturer recipe quantities/method | Promotional reference, not BOM |
| SRC-28 | [Torani Summer 2021 recipe guide](https://www.torani.com/media/pdfs/TOR107_SummerTrends2021-DigitalPourcast_FINAL_1_.pdf) | Shaken Lychee Palmer, Lychee Lemonade Splash, Mango Agua formulas | Historical campaign PDF; not BOM |
| SRC-29 | [Monin flavour/package catalogue](https://apps.monin.com/storage/app/media/Flavor%20Lists/P501%20Flavor%20List%20Single%20Pages%2012-25.pdf) | Manufacturer package/flavour context | No Vietnamese purchase price |
| SRC-30 | [CloudMart general transaction terms](https://cloudmart.vn/giao-dich-chung/) | Website prices include VAT and exclude discounts, delivery and other costs | General terms only; no accepted quote or Hoi An landed price |
| SRC-31 | [CloudMart Premier Win cocoa powder](https://cloudmart.vn/san-pham/bot-cacao-premier-win-250gr/) | Exact 250 g SKU, 160,000 VND and in-stock metadata | No accepted quote or Recipe allocation |
| SRC-32 | [CloudMart President unsalted butter](https://cloudmart.vn/san-pham/bo-lat-president-250g/) | Exact 250 g SKU, 80,000 VND sale price, 88,000 VND regular price and in-stock metadata | Promotional price is not a stable baseline or accepted quote |

## Final research disposition

- Ingredient suppliers with usable first-party leads: **7**.
- Packaging suppliers/manufacturers with usable public leads: **2**.
- Distinct ingredient SKUs tabulated: **37**. Of these, **36** have an unambiguous displayed price and **1** has a conflicting exact price classified `UNVERIFIED`.
- Packaging evidence: **2 exact priced SKUs**, **1 priced configuration/service line**, and **1 historical/reference price range**. These are not four distinct packaging SKUs.
- Public manufacturer recipe references tabulated: **5**.
- Commercial V1 evidence coverage: **11/28** with an exact priced-ingredient lead; **2/28** with conditional priced-component leads because buy-versus-make/Recipe is unresolved; **1/28** with an exact unpriced ingredient specification; **10/28** with only ingredient-category/generic supplier leads; **3/28** with packaging-only evidence; **1/28** with no usable research lead. Reference recipes overlap three Products.
- Commercial V1 Products with reliable unit cost and gross margin: **0/28**.
- Hoi An opportunity: a credible Da Nang/Điện Bàn supplier shortlist exists; actual Hoi An delivery, current availability, accepted price, tax and MOQ remain unverified.

## 13. 2026-11-28 BUY_FINISHED provisional planning shortlist

This dated addendum records Owner-authorized public research for planning and scenario comparison only. It is not CE-02 submission or acceptance, supplier approval, a CE-03 decision, an RFQ, a quotation, a purchase authorization, or canonical recording authority. No supplier was contacted. `MUF` remains deferred. The three selections below preserve the separately approved CRO/CHE/BRO preferences and do not establish a complete technical specification.

| Product | Provisional planning lead | Why it is the strongest public lead reviewed | Confirmed public facts (accessed 2026-11-28) | Material unknowns / conflicts | Public price disposition |
|---|---|---|---|---|---|
| CRO | [Le Bordeaux Bakery](https://lebordeauxbakery.com/) | Da Nang wholesale bakery, explicit hospitality/catering orientation, local production presence, and a listed `Classic` croissant make it a stronger logistics/form lead than a Hanoi frozen product that requires finishing. | The first-party site identifies the business as a Da Nang wholesale supplier, lists Croissant variants `Classic / Big / Chocolate / Almond cream / Almond Chocolate / Apple / Salted Egg`, and asks customers to place special orders 24 hours in advance. The 24-hour statement is a pre-order request, not a delivery commitment. | No exact SKU, item weight/dimensions, ingredient/allergen declaration, fully-baked/ready-to-serve confirmation, pack, shelf life, Hoi An delivery term or SLA, MOQ, tax, or price. Supplier evidence and qualified constraints remain required. | `PRICE_NOT_PUBLICLY_AVAILABLE` |
| CHE | [Ember Foods New York cheesecake B2B](https://emberfoods.vn/tin-tuc-banh-ngot/nha-phan-phoi-banh-cheesecake-new-york-gia-si-b2b/) | The product direction most closely matches the approved traditional New York-style preference and the source explicitly describes B2B capacity, industrial packaging, cold-chain delivery, and business documentation. | The first-party page describes New York cheesecake, storage at 0–4°C, a stated best-use period of 5–7 days, B2B volumes of 300–5,000 cakes/day, private-label support, and HACCP CODEX 2020/GMP claims. | No exact SKU, pre-portioned slice identity, slice weight/dimensions, full formulation/allergens, pack, exact MOQ for this configuration, Hoi An cold-chain feasibility/cost, quotation, or public price. Certification claims remain supplier claims until independently verified/admitted. | `PRICE_NOT_PUBLICLY_AVAILABLE` |
| BRO | [43 Factory / XLIII Coffee](https://43factory.coffee/en/menu-xliii-coffee-hoi-an/) | The source has an operating Hội An presence and publicly lists a brownie; Da Nang public food-product records also identify a `SOURDOUGH BROWNIE` under the 43 Factory name. This is the best local product lead, but not yet a demonstrated wholesale supplier. | First-party Hội An and Da Nang menus list Brownie; a first-party production article states its bakery makes sourdough brownie using cacao/chocolate-related ingredients. | No wholesale offer, exact SKU, price, pack, weight/dimensions, complete ingredients/allergens, nut/cross-contact declaration, shelf life, traceability, delivery, MOQ, or proof that the product satisfies the approved without-added-nuts preference. The Saigonese Baguette `B03` lead is not selected because its public ingredient list explicitly includes walnuts. | `PRICE_NOT_PUBLICLY_AVAILABLE` |

### 13.1 Comparison notes and planning boundary

- CRO alternative: [Nguyễn Sơn SKU 115516](https://nguyenson.vn/products/banh-croissant-dong-lanh) publishes 57,000 VND for 3 pieces / 150 g, ingredients, 30-day frozen life and storage at or below -5°C. It is a useful `PUBLIC_REFERENCE_PRICE`, but its frozen/finish-before-service path and Hanoi-centered distribution are weaker matches for the approved fully-baked, ready-to-serve direction and Hội An delivery feasibility.
- CHE alternative: [Saint-Honoré New York Cheesecake 1P](https://hcm.sainthonore.com.vn/new-york-cheesecake-1p/) remains a retail benchmark, not a wholesale quotation or proved Hội An source. Ember Foods is preferred for provisional B2B planning despite its missing exact SKU and public price.
- BRO alternatives: [Saigonese Baguette B03](https://saigonesebaguette.vn/products/brownie/) publishes 20,000 VND and a 22 g piece, but explicitly includes walnuts and therefore conflicts with the approved no-added-nuts preference. [Saint-Honoré Brownie 1P](https://hcm.sainthonore.com.vn/brownie-1p/) publishes product code `2100144` and a 60,000 VND retail price but was displayed out of stock and does not publish the evidence needed to establish the formulation preference.
- These planning selections may be changed by later admitted evidence. They must not populate the BUY or Costing CSVs, must not be represented as accepted suppliers, and must not change the `0/52` evidence-backed costing baseline.
