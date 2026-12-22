defmodule ClothingStore.Purchasing.Order do
  @moduledoc """
  An order of new stock. `status` starts as `ordered` and ends as `received` (its
  items were added to the stock) or `cancelled`, at `closed_at`.
  """
  use Ecto.Schema

  schema "purchase_orders" do
    field :status, :string, default: "ordered"
    field :closed_at, :utc_datetime

    has_many :items, ClothingStore.Purchasing.OrderItem,
      foreign_key: :purchase_order_id,
      preload_order: [asc: :id]

    timestamps(type: :utc_datetime)
  end
end
