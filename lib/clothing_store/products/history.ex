defmodule ClothingStore.Products.History do
  @moduledoc """
  The version history of products: each state a product was in, what its price was,
  and putting an earlier state back.
  """

  import Ecto.Query, warn: false
  alias ClothingStore.Products
  alias ClothingStore.Products.{Product, Version}
  alias ClothingStore.Repo

  @snapshot_fields ~w(title description category price stock tags photo discount_percent discount_starts_on discount_ends_on)a
  # what restoring a version puts back: everything but the stock
  @revertable Enum.map(@snapshot_fields -- [:stock], &to_string/1)

  @doc "A product's versions, newest first."
  def list_versions(product_id, limit \\ 30) do
    Version
    |> where([v], v.product_id == ^product_id)
    |> order_by(desc: :inserted_at, desc: :id)
    |> limit(^limit)
    |> Repo.all()
  end

  @doc """
  The prices a product had, newest first, as `{price, since}`, from its versions
  (newest first): the first version and each change of the price.
  """
  def price_history(versions) do
    for %Version{} = version <- Enum.reverse(versions),
        version.action == "created" or Map.has_key?(version.changes, "price"),
        reduce: [] do
      history ->
        [{Decimal.new(to_string(version.snapshot["price"])), version.inserted_at} | history]
    end
  end

  @doc "Puts back a version's title, description, category, price, tags and photo (not the stock)."
  def revert_to_version(%Product{} = product, version_id) do
    with {:ok, version_id} <- Products.cast_id(version_id),
         %Version{snapshot: snapshot} <-
           Repo.get_by(Version, id: version_id, product_id: product.id) do
      Products.update_product(product, Map.take(snapshot, @revertable))
    else
      _ -> {:error, :not_found}
    end
  end

  @doc "Records the state `product` is in after `action`, with that action's `changes`."
  def log(product, action, changes) do
    Repo.insert!(%Version{
      product_id: product.id,
      action: action,
      snapshot:
        product |> Map.take(@snapshot_fields) |> Map.new(fn {k, v} -> {to_string(k), v} end),
      changes: changes
    })
  end
end
