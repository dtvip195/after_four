class AllowUnanchoredTargetBrands < ActiveRecord::Migration[8.1]
  def up
    execute trigger_function_sql(allow_unanchored: true)
  end

  def down
    execute <<~SQL
      DO $block$
      BEGIN
        IF EXISTS (SELECT 1 FROM public.brands WHERE organization_id IS NULL) THEN
          RAISE EXCEPTION 'Cannot restore mandatory compatibility anchors while unanchored Brands exist';
        END IF;
      END
      $block$;
    SQL
    execute trigger_function_sql(allow_unanchored: false)
  end

  private

  def trigger_function_sql(allow_unanchored:)
    nullable_guard = allow_unanchored ? "IF v_organization_id IS NULL THEN RETURN NEW; END IF;" : ""
    <<~SQL
      CREATE OR REPLACE FUNCTION public.platform_validate_brand_anchor()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        v_brand_id uuid;
        v_organization_id uuid;
      BEGIN
        IF TG_TABLE_NAME = 'brands' THEN
          v_brand_id := NEW.id;
          v_organization_id := NEW.organization_id;
        ELSE
          SELECT brands.id, brands.organization_id
          INTO v_brand_id, v_organization_id
          FROM public.brands
          WHERE brands.organization_id = NEW.id;
          IF NOT FOUND THEN
            RETURN NEW;
          END IF;
        END IF;

        #{nullable_guard}

        IF NOT EXISTS (
          SELECT 1
          FROM public.organizations
          WHERE organizations.id = v_organization_id
            AND organizations.brand_id = v_brand_id
        ) THEN
          RAISE EXCEPTION USING
            ERRCODE = '23514',
            MESSAGE = 'Brand compatibility anchor must be an Organization belonging to that Brand';
        END IF;
        RETURN NEW;
      END
      $function$;
    SQL
  end
end
