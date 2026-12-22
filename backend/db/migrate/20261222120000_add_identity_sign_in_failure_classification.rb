class AddIdentitySignInFailureClassification < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE FUNCTION public.identity_classify_brand_sign_in_failure(
        p_brand_identifier varchar,
        p_username varchar,
        p_password varchar
      ) RETURNS varchar
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_brand public.brands%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_password_digest varchar := '$2a$12$dq85BXQldA2vG8XYS2G.s.e2Dd6Fxu/uAQPZnCVOihRDkt4IV3cNm';
        v_now timestamptz := clock_timestamp();
      BEGIN
        IF p_brand_identifier IS NULL OR length(btrim(p_brand_identifier)) NOT BETWEEN 1 AND 100 THEN
          RETURN 'brand_not_found';
        END IF;

        SELECT brands.* INTO v_brand
        FROM public.brands AS brands
        WHERE brands.id::text = lower(btrim(p_brand_identifier))
           OR lower(brands.slug) = lower(btrim(p_brand_identifier))
        LIMIT 1;

        IF NOT FOUND THEN
          RETURN 'brand_not_found';
        END IF;
        IF v_brand.platform_status <> 'active' THEN
          RETURN 'brand_inactive';
        END IF;
        IF p_username IS NULL OR length(btrim(p_username)) NOT BETWEEN 3 AND 100 THEN
          RETURN 'account_not_found';
        END IF;

        SELECT users.* INTO v_user
        FROM public.users AS users
        WHERE users.brand_id = v_brand.id
          AND lower(users.username) = lower(btrim(p_username))
        LIMIT 1;

        IF NOT FOUND THEN
          RETURN 'account_not_found';
        END IF;
        IF v_user.status <> 'active'
          OR (v_user.locked_at IS NOT NULL AND v_user.locked_at > v_now - interval '15 minutes') THEN
          RETURN 'account_inactive';
        END IF;

        v_password_digest := v_user.encrypted_password;
        IF p_password IS NULL OR length(p_password) NOT BETWEEN 1 AND 128
          OR v_password_digest COLLATE "C" !~ '^\\$2[aby]\\$[0-9]{2}\\$[./A-Za-z0-9]{53}$'
          OR public.crypt(p_password, v_password_digest) <> v_password_digest THEN
          RETURN 'invalid_password';
        END IF;

        RETURN 'membership_not_found';
      END;
      $function$;
    SQL
  end

  def down
    execute "DROP FUNCTION IF EXISTS public.identity_classify_brand_sign_in_failure(varchar, varchar, varchar)"
  end
end
