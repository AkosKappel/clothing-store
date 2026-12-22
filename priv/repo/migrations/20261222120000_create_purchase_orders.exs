defmodule ClothingStore.Repo.Migrations.CreatePurchaseOrders do
  use Ecto.Migration

  def change do
    create table(:purchase_orders) do
      add :status, :string, null: false, default: "ordered"
      add :closed_at, :utc_datetime
      timestamps(type: :utc_datetime)
    end

    create constraint(:purchase_orders, :known_status,
             check: "status IN ('ordered', 'received', 'cancelled')"
           )

    create table(:purchase_order_items) do
      add :purchase_order_id, references(:purchase_orders, on_delete: :delete_all), null: false
      add :product_id, references(:products, on_delete: :delete_all), null: false
      add :quantity, :integer, null: false
    end

    create constraint(:purchase_order_items, :positive_quantity, check: "quantity > 0")
    create unique_index(:purchase_order_items, [:purchase_order_id, :product_id])
    create index(:purchase_order_items, [:product_id])
  end
end
