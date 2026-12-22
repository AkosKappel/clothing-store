defmodule ClothingStore.Purchasing.OrderItem do
  @moduledoc "How many units of one product a purchase order brings."
  use Ecto.Schema

  schema "purchase_order_items" do
    field :quantity, :integer
    belongs_to :order, ClothingStore.Purchasing.Order, foreign_key: :purchase_order_id
    belongs_to :product, ClothingStore.Products.Product
  end
end
