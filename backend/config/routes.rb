process_role = ENV.fetch("AFTER_FOUR_PROCESS_ROLE", "combined")
unless %w[authentication runtime preparation_worker combined].include?(process_role)
  raise "AFTER_FOUR_PROCESS_ROLE must be authentication, runtime, preparation_worker, or combined"
end

Rails.application.routes.draw do
  devise_for :users,
    class_name: "Identity::Infrastructure::Persistence::UserRecord",
    skip: :all

  get "/health/live", to: "health/live#show"
  get "/health/ready", to: "health/ready#show"

  namespace :api do
    namespace :v1 do
      if %w[authentication combined].include?(process_role)
        namespace :auth do
          post "session", to: "sessions#create"
        end
      end

      if %w[runtime combined].include?(process_role)
        namespace :auth do
          resource :session, only: %i[show destroy]
        end

        get "brands/:brand_id/catalog-administration", to: "catalog_administration#index"
        get "catalog-contexts", to: "catalog_contexts#index"
        get "pos/catalog-contexts", to: "pos_catalog_contexts#index"
        post "brands/:brand_id/catalog/categories", to: "catalog_administration#create_category"
        patch "brands/:brand_id/catalog/categories/:id", to: "catalog_administration#update_category"
        post "brands/:brand_id/catalog/categories/:id/transitions", to: "catalog_administration#transition_category"
        post "brands/:brand_id/catalog/products", to: "catalog_administration#create_product"
        patch "brands/:brand_id/catalog/products/:id", to: "catalog_administration#update_product"
        post "brands/:brand_id/catalog/variants", to: "catalog_administration#create_variant"
        patch "brands/:brand_id/catalog/variants/:id", to: "catalog_administration#update_variant"
        post "brands/:brand_id/catalog/variants/:id/transitions", to: "catalog_administration#transition_variant"
        post "brands/:brand_id/catalog/modifier-groups", to: "catalog_administration#create_modifier_group"
        patch "brands/:brand_id/catalog/modifier-groups/:id", to: "catalog_administration#update_modifier_group"
        post "brands/:brand_id/catalog/modifier-groups/:id/transitions", to: "catalog_administration#transition_modifier_group"
        post "brands/:brand_id/catalog/modifier-options", to: "catalog_administration#create_modifier_option"
        patch "brands/:brand_id/catalog/modifier-options/:id", to: "catalog_administration#update_modifier_option"
        post "brands/:brand_id/catalog/modifier-options/:id/transitions", to: "catalog_administration#transition_modifier_option"
        put "brands/:brand_id/catalog/modifier-applications", to: "catalog_administration#upsert_modifier_application"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions", to: "catalog_administration#create_price"
        patch "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id", to: "catalog_administration#update_price"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id/submissions", to: "catalog_administration#submit_price"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id/publications", to: "catalog_administration#publish_price"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id/cancellations", to: "catalog_administration#cancel_price"
        put "brands/:brand_id/branches/:branch_id/catalog/assortment", to: "catalog_administration#upsert_assortment"
        post "brands/:brand_id/branches/:branch_id/catalog/menu-publications", to: "catalog_administration#publish_menu"

        scope "/branches/:branch_id" do
          get "catalog", to: "catalog#index"
          get "menu", to: "catalog#menu"
          post "catalog-quotes", to: "catalog#quote"
          resources :orders, only: %i[index show]
          post "orders", to: "order_operations#create"
          post "orders/:order_id/items", to: "order_operations#add_item"
          patch "orders/:order_id/items/:id", to: "order_operations#change_item_quantity"
          post "orders/:order_id/items/:id/removals", to: "order_operations#remove_item"
          post "orders/:order_id/pricing", to: "order_operations#reprice"
          post "orders/:order_id/confirmations", to: "order_operations#confirm"
          get "orders/:order_id/payment", to: "payments#show"
          post "orders/:order_id/payment-attempts/cash-confirmations",
            to: "payment_operations#confirm_cash"
          post "orders/:order_id/payment-evidence/customer-claims",
            to: "payment_operations#record_customer_claim"
          post "orders/:order_id/payment-evidence/bank-observations",
            to: "payment_operations#record_bank_observation"
          post "orders/:order_id/payment-reconciliation-cases/:case_id/approvals",
            to: "payment_operations#approve_reconciliation"
          post "orders/:order_id/payment-reconciliation-cases/:case_id/rejections",
            to: "payment_operations#reject_reconciliation"
          post "orders/:order_id/payment-reconciliation-cases/:case_id/reopenings",
            to: "payment_operations#reopen_reconciliation"
          post "orders/:order_id/refunds", to: "payment_operations#request_refund"
          post "orders/:order_id/refunds/:refund_id/approvals",
            to: "payment_operations#approve_refund"
          post "orders/:order_id/refunds/:refund_id/executions",
            to: "payment_operations#execute_refund"
          post "orders/:order_id/refunds/:refund_id/execution-failures",
            to: "payment_operations#fail_refund_execution"
          get "orders/:order_id/payment-activity", to: "payment_operations#activity"
          get "orders/:order_id/preparation", to: "preparation_dispatches#show"
          resources :preparation_tickets, path: "preparation-tickets", only: %i[index show]
          post "preparation-tickets/:ticket_id/items/:id/starts",
            to: "preparation_execution#start_item"
          post "preparation-tickets/:ticket_id/items/:id/completions",
            to: "preparation_execution#complete_item"
          post "preparation-tickets/:id/completions",
            to: "preparation_execution#complete_ticket"
        end

      end

      match "*unmatched", to: "errors#not_found", via: :all
    end
  end
end
