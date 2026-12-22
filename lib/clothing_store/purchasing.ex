defmodule ClothingStore.Purchasing do
  @moduledoc """
  Purchase orders: what to reorder, what is on the way, and the deliveries that
  add it to the stock. Changes are broadcast on "purchase_orders" as
  `:purchase_orders_changed`.
  """
  import Ecto.Query

  alias ClothingStore.{ActivityFeed, Products, Repo, Transactions}
  alias ClothingStore.Purchasing.{Order, OrderItem}

  # sales window for the suggestions, the same as the product page's forecast
  @forecast_days 30
  @max_quantity 1_000
  # keeps visitors of the public demo from piling up orders until the nightly reset
  @max_open_orders 20

  @doc "The most units of one product an order may hold."
  def max_quantity, do: @max_quantity

  @doc "How many orders may be on the way at once."
  def max_open_orders, do: @max_open_orders

  @doc """
  Every product with its recent sales (`sold`), the units on the way (`incoming`)
  and how many to order (`suggested`) so the stock covers another #{@forecast_days} days and
  isn't low; the largest suggestions first, then the emptiest products.
  """
  def suggestions do
    sold = Transactions.units_sold(@forecast_days)
    incoming = incoming()

    Products.active()
    |> Repo.all()
    |> Enum.map(fn product ->
      sold = Map.get(sold, product.id, 0)
      incoming = Map.get(incoming, product.id, 0)

      %{
        product: product,
        sold: sold,
        incoming: incoming,
        suggested: suggested(product.stock + incoming, sold)
      }
    end)
    |> Enum.sort_by(&{-&1.suggested, &1.product.stock, &1.product.title})
  end

  # a product low on stock gets at least a restock: once it is sold out, it has no
  # sales to go by
  defp suggested(available, sold) do
    at_least = if available <= Products.low_stock(), do: Products.restock_amount(), else: 0
    available |> Transactions.reorder_quantity(sold) |> max(at_least) |> min(@max_quantity)
  end

  @doc "Units on the way per product id."
  def incoming do
    from(i in OrderItem,
      join: o in assoc(i, :order),
      where: o.status == "ordered",
      group_by: i.product_id,
      select: {i.product_id, sum(i.quantity)}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc "One page of orders with their items: the open ones first, then the newest."
  def page_orders(page, per_page) do
    total_entries = Repo.aggregate(Order, :count)
    total_pages = max(ceil(total_entries / per_page), 1)
    page = page |> max(1) |> min(total_pages)

    entries =
      from(o in Order,
        order_by: [desc: o.status == "ordered", desc: o.inserted_at, desc: o.id],
        limit: ^per_page,
        offset: ^((page - 1) * per_page),
        preload: [items: :product]
      )
      |> Repo.all()

    %{entries: entries, page: page, total_pages: total_pages, total_entries: total_entries}
  end

  @doc """
  Orders `%{product_id => quantity}`, both as they come from the form; products
  with an empty or zero quantity are left out.
  """
  def create_order(quantities) when is_map(quantities) do
    with {:ok, items} <- parse_items(quantities),
         :ok <- check_room() do
      order = Repo.insert!(%Order{items: items})
      broadcast()
      {:ok, order}
    end
  end

  def create_order(_quantities), do: {:error, :invalid}

  defp parse_items(quantities) do
    items =
      quantities
      |> Enum.reject(fn {_id, quantity} -> quantity in ["", "0", 0] end)
      |> Enum.map(fn {id, quantity} ->
        with {:ok, quantity} when quantity in 1..@max_quantity <-
               Ecto.Type.cast(:integer, quantity),
             %{id: id} <- Products.get_product(id) do
          %OrderItem{product_id: id, quantity: quantity}
        else
          _ -> :invalid
        end
      end)

    cond do
      items == [] -> {:error, :empty}
      :invalid in items -> {:error, :invalid}
      # "7" and "07" are the same product
      Enum.uniq_by(items, & &1.product_id) != items -> {:error, :invalid}
      true -> {:ok, items}
    end
  end

  defp check_room do
    open = Repo.aggregate(from(o in Order, where: o.status == "ordered"), :count)
    if open < @max_open_orders, do: :ok, else: {:error, :too_many_open}
  end

  @doc """
  Books a delivery: closes the order and adds its items to the stock, all or
  nothing. `{:error, :not_open}` when it was already delivered or cancelled.
  """
  def receive_order(id) do
    Repo.transaction(fn ->
      order = close(id, "received")

      # in id order, so two deliveries at once can't lock each other out
      items = Repo.all(from(i in OrderItem, where: i.purchase_order_id == ^order.id))

      received =
        for item <- Enum.sort_by(items, & &1.product_id),
            do: {Products.receive_stock(item.product_id, item.quantity), item.quantity}

      {order, received}
    end)
    |> case do
      {:ok, {order, received}} ->
        Products.broadcast_received(for {product, _quantity} <- received, do: product)
        ActivityFeed.delivery_event(order, Enum.map(received, &elem(&1, 1)))
        broadcast()
        {:ok, order}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc "Cancels an open order; `{:error, :not_open}` when it was already closed."
  def cancel_order(id) do
    with {:ok, order} <- Repo.transaction(fn -> close(id, "cancelled") end) do
      broadcast()
      {:ok, order}
    end
  end

  # the status check and the change are one statement, so an order closes only once
  defp close(id, status) do
    now = DateTime.utc_now(:second)

    with {:ok, id} <- Products.cast_id(id),
         {1, [order]} <-
           from(o in Order, where: o.id == ^id and o.status == "ordered", select: o)
           |> Repo.update_all(set: [status: status, closed_at: now, updated_at: now]) do
      order
    else
      _ -> Repo.rollback(:not_open)
    end
  end

  defp broadcast,
    do:
      Phoenix.PubSub.broadcast(
        ClothingStore.PubSub,
        "purchase_orders",
        :purchase_orders_changed
      )
end
