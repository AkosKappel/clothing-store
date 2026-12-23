defmodule ClothingStore.Products do
  @moduledoc """
  The Products context.
  """

  import Ecto.Query, warn: false
  alias ClothingStore.ActivityFeed
  alias ClothingStore.Products.{History, Product, Variant}
  alias ClothingStore.Repo

  # the public demo resets nightly; this keeps visitors from filling the database until then
  @max_products 200
  # pg_advisory_xact_lock key that serializes creates, so the cap can't be overshot
  @create_lock 7_201_001

  @max_id 9_223_372_036_854_775_807

  # a product with this many or fewer left counts as low on stock
  @low_stock 5

  @doc "Products that aren't deleted, the base of every catalogue query."
  def active, do: from(p in Product, where: is_nil(p.deleted_at))

  @doc "The stock level at or below which a product is low on stock."
  def low_stock, do: @low_stock

  @doc "How many products are out of stock and how many are low (but not out)."
  def stock_alerts do
    from(p in active(),
      select: %{
        out: filter(count(p.id), p.stock == 0),
        low: filter(count(p.id), p.stock > 0 and p.stock <= ^@low_stock)
      }
    )
    |> Repo.one()
  end

  @doc "The most products the catalogue may hold."
  def max_products, do: @max_products

  @doc """
  Returns the list of products.

  ## Examples

      iex> list_products()
      [%Product{}, ...]

  """
  def list_products(filters \\ %{}) do
    active()
    |> apply_filters(filters)
    |> sort(filters["sort"])
    |> Repo.all()
  end

  @doc "One page of the catalogue, newest first: `limit` products after the first `offset`."
  def page_products(offset, limit) do
    active()
    |> sort("newest")
    |> offset(^offset)
    |> limit(^limit)
    |> Repo.all()
  end

  @doc "How many products the catalogue holds."
  def count_products, do: Repo.aggregate(active(), :count)

  # what a customer pays on `today`, the SQL twin of Product.sale_price/2: visitors sort and
  # filter by the price they see
  defmacrop sale_price(product, today) do
    quote do
      fragment(
        "CASE WHEN ? BETWEEN ? AND ? THEN round(? * (100 - ?) / 100, 2) ELSE ? END",
        type(unquote(today), :date),
        unquote(product).discount_starts_on,
        unquote(product).discount_ends_on,
        unquote(product).price,
        unquote(product).discount_percent,
        unquote(product).price
      )
    end
  end

  # the id keeps the order stable when the sorted values tie
  defp sort(query, "price_asc"),
    do: order_by(query, [p], asc: sale_price(p, ^Date.utc_today()), desc: p.id)

  defp sort(query, "price_desc"),
    do: order_by(query, [p], desc: sale_price(p, ^Date.utc_today()), desc: p.id)

  defp sort(query, "stock_asc"), do: order_by(query, [p], asc: p.stock, desc: p.id)
  defp sort(query, "stock_desc"), do: order_by(query, [p], desc: p.stock, desc: p.id)

  defp sort(query, "title"),
    do: order_by(query, [p], asc: fragment("lower(?)", p.title), asc: p.id)

  defp sort(query, _newest), do: order_by(query, [p], desc: p.inserted_at, desc: p.id)

  # Filters come straight from query params: a missing, non-string or unparsable
  # value leaves that filter out rather than failing the request.
  defp apply_filters(query, filters) do
    query
    |> filter_category(filters["category"])
    |> filter_price(:min, parse_price(filters["min_price"]))
    |> filter_price(:max, parse_price(filters["max_price"]))
    |> filter_in_stock(filters["in_stock"])
    |> filter_low_stock(filters["low_stock"])
    |> filter_tags(filters["tags"])
    |> filter_search(filters["q"])
  end

  # case-insensitive substring match on title, description, category and tags;
  # % and _ in the search are matched literally
  defp filter_search(query, search) when is_binary(search) do
    case String.trim(search) do
      "" ->
        query

      search ->
        pattern = "%" <> String.replace(search, ~r/[\\%_]/, "\\\\\\0") <> "%"

        from(p in query,
          where:
            ilike(p.title, ^pattern) or ilike(p.description, ^pattern) or
              ilike(p.category, ^pattern) or
              fragment("array_to_string(?, ' ') ILIKE ?", p.tags, ^pattern)
        )
    end
  end

  defp filter_search(query, _search), do: query

  defp filter_category(query, category) when is_binary(category) and category not in ["", "All"],
    do: from(p in query, where: p.category == ^category)

  defp filter_category(query, _category), do: query

  defp parse_price(price) when is_binary(price) do
    case Float.parse(price) do
      {value, _rest} -> value
      :error -> nil
    end
  end

  defp parse_price(_price), do: nil

  defp filter_price(query, _bound, nil), do: query

  defp filter_price(query, :min, value),
    do: from(p in query, where: sale_price(p, ^Date.utc_today()) >= ^value)

  defp filter_price(query, :max, value),
    do: from(p in query, where: sale_price(p, ^Date.utc_today()) <= ^value)

  defp filter_in_stock(query, "true"), do: from(p in query, where: p.stock > 0)
  defp filter_in_stock(query, _in_stock), do: query

  defp filter_low_stock(query, "true"), do: from(p in query, where: p.stock <= ^@low_stock)
  defp filter_low_stock(query, _low_stock), do: query

  defp filter_tags(query, tags) when is_list(tags) and tags != [] do
    if Enum.all?(tags, &is_binary/1),
      do: from(p in query, where: fragment("? && ?", p.tags, ^tags)),
      else: query
  end

  defp filter_tags(query, _tags), do: query

  @doc """
  Turns tags from a form or query string ("a, b" or a list) into a clean list of strings.

      iex> parse_tags(" summer, ,sale ")
      ["summer", "sale"]
  """
  def parse_tags(tags) when is_binary(tags), do: tags |> String.split(",") |> clean_tags()
  def parse_tags(tags) when is_list(tags), do: clean_tags(tags)
  # missing, or a map from ?tags[a]=b
  def parse_tags(_tags), do: []

  defp clean_tags(tags) do
    tags |> Enum.filter(&is_binary/1) |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
  end

  @doc "Whether the catalogue holds as many products as the demo allows."
  def catalogue_full?, do: count_products() >= @max_products

  @doc """
  Returns the list of unique categories, in alphabetical order.

  ## Examples

      iex> list_categories()
      ["Clothing", "Electronics", ...]

  """
  def list_categories do
    [
      "All"
      | active()
        |> select([p], p.category)
        |> distinct(true)
        |> order_by([p], p.category)
        |> Repo.all()
    ]
  end

  @doc """
  Returns the list of unique tags across all products.

  ## Examples

      iex> list_tags()
      ["Summer", "Winter", "Sale", ...]

  """
  def list_tags do
    active()
    |> select([p], fragment("DISTINCT unnest(tags)"))
    |> Repo.all()
    |> Enum.sort()
  end

  @doc """
  Gets a single product.

  Raises `Ecto.NoResultsError` if the Product does not exist.

  ## Examples

      iex> get_product!(123)
      %Product{}

      iex> get_product!(456)
      ** (Ecto.NoResultsError)

  """
  def get_product!(id),
    do: get_product(id) || raise(Ecto.NoResultsError, queryable: Product)

  @doc "Like `get_product!/1`, but `nil` when there is no such product (or the id is not one)."
  def get_product(id) do
    case cast_id(id) do
      {:ok, id} -> active() |> Repo.get(id) |> Repo.preload(:variants)
      :error -> nil
    end
  end

  @doc "An id from a URL or form as `{:ok, id}`, or `:error` when no row could have it."
  def cast_id(id) do
    case Ecto.Type.cast(:id, id) do
      # ids beyond bigint would crash the query
      {:ok, id} when id in 1..@max_id -> {:ok, id}
      _ -> :error
    end
  end

  @doc """
  Creates a product.

  ## Examples

      iex> create_product(%{field: value})
      {:ok, %Product{}}

      iex> create_product(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_product(attrs \\ %{}),
    do: attrs |> insert_product() |> announce("created", nil)

  # the save alone: the caller announces it once it is committed
  defp insert_product(attrs) do
    changeset = Product.changeset(%Product{variants: []}, attrs)

    Repo.transaction(fn ->
      Repo.query!("SELECT pg_advisory_xact_lock($1)", [@create_lock])

      case changeset |> check_catalogue_limit() |> Repo.insert() do
        {:ok, product} -> product
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  defp check_catalogue_limit(changeset) do
    if catalogue_full?() do
      Ecto.Changeset.add_error(
        changeset,
        :base,
        "The demo is limited to %{max} products",
        max: @max_products
      )
    else
      changeset
    end
  end

  @doc """
  Saves a batch of `{ref, :create, attrs}` and `{ref, {:update, id}, attrs}` in one
  transaction: a save that fails undoes the ones before it. The feed, the history and
  open pages hear about the products only once all of them are saved.

  Returns `{:ok, %{created: n, updated: n}}`, or `{:error, {ref, reason}}` with the
  changeset or `:not_found` of the first save that failed.
  """
  def save_all(saves) do
    with {:ok, saved} <- Repo.transaction(fn -> Enum.map(saves, &save_one/1) end) do
      for {kind, before, product} <- saved, do: log_event({:ok, product}, kind, before)

      # one message for all of them, so open pages load once and not once per product
      products = for {_kind, _before, product} <- saved, do: product
      Phoenix.PubSub.broadcast(ClothingStore.PubSub, "products", {:products_saved, products})

      counts = Enum.frequencies_by(saved, &elem(&1, 0))
      {:ok, %{created: counts["created"] || 0, updated: counts["updated"] || 0}}
    end
  end

  defp save_one({ref, :create, attrs}),
    do: {"created", nil, attrs |> insert_product() |> saved_or_rollback(ref)}

  defp save_one({ref, {:update, id}, attrs}) do
    case get_product(id) do
      nil -> Repo.rollback({ref, :not_found})
      current -> {"updated", current, current |> save_product(attrs) |> saved_or_rollback(ref)}
    end
  end

  defp saved_or_rollback({:ok, product}, _ref), do: product
  defp saved_or_rollback({:error, changeset}, ref), do: Repo.rollback({ref, changeset})

  @stale_message "Someone else saved this product while you were editing it. Check your changes and save again to keep them."

  @doc """
  Updates a product.

  ## Examples

      iex> update_product(product, %{field: new_value})
      {:ok, %Product{}}

      iex> update_product(product, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_product(%Product{} = product, attrs),
    do: product |> save_product(attrs) |> announce("updated", product)

  defp save_product(product, attrs) do
    product
    |> Repo.preload(:variants)
    |> Product.changeset(attrs)
    |> Ecto.Changeset.optimistic_lock(:lock_version)
    |> Repo.update(stale_error_field: :base, stale_error_message: @stale_message)
  end

  @restock_amount 10

  @doc "How many items one restock adds."
  def restock_amount, do: @restock_amount

  @doc """
  Adds #{@restock_amount} to a product's stock, capped at the largest stock a product may have;
  with variants, to the variant with the least stock. The product is locked first, as sales,
  deliveries and edits do, so two restocks at once both count and none can deadlock.
  """
  def restock_product(%Product{id: id} = product) do
    Repo.transaction(fn ->
      current =
        Repo.one(from(p in active(), where: p.id == ^id, lock: "FOR UPDATE")) ||
          Repo.rollback(:not_found)

      amount = @restock_amount |> min(Product.max_amount() - current.stock) |> max(0)

      emptiest =
        from(v in Variant,
          where: v.product_id == ^id,
          order_by: [asc: v.stock, asc: v.id],
          limit: 1,
          select: v.id
        )

      Repo.update_all(from(v in Variant, where: v.id == subquery(emptiest)), inc: [stock: amount])

      {1, [restocked]} =
        Repo.update_all(from(p in Product, where: p.id == ^id, select: p),
          inc: [stock: amount, lock_version: 1],
          set: [updated_at: DateTime.utc_now(:second)]
        )

      restocked
    end)
    |> case do
      {:ok, restocked} ->
        {:ok, restocked}
        |> log_event("restocked", product)
        |> notify_subscribers(:product_updated)

      {:error, :not_found} ->
        {:error, :not_found}
    end
  end

  @doc """
  Adds a delivery of `quantity` units to a product's stock, up to the largest stock
  a product may have. With sizes, each unit goes to the size with the least stock.
  Runs inside the caller's transaction; pages hear about it from `broadcast_received/1`
  once that has committed. A deleted product counts too, as its delete can be undone.
  """
  def receive_stock(product_id, quantity) do
    product = Repo.one!(from(p in Product, where: p.id == ^product_id, lock: "FOR UPDATE"))

    variants =
      Repo.all(from(v in Variant, where: v.product_id == ^product_id, lock: "FOR UPDATE"))

    quantity = quantity |> min(Product.max_amount() - product.stock) |> max(0)

    for {id, units} <- share_out(variants, quantity),
        do: Repo.update_all(from(v in Variant, where: v.id == ^id), inc: [stock: units])

    {1, [received]} =
      Repo.update_all(from(p in Product, where: p.id == ^product_id, select: p),
        inc: [stock: quantity, lock_version: 1],
        set: [updated_at: DateTime.utc_now(:second)]
      )

    History.log(received, "restocked", ActivityFeed.changes(product, received))
    received
  end

  # how many of `quantity` units each variant gets, as %{id => units}
  defp share_out([], _quantity), do: %{}

  defp share_out(variants, quantity) do
    levels = Map.new(variants, &{&1.id, &1.stock})

    1..quantity//1
    |> Enum.reduce(levels, fn _unit, levels ->
      {id, _stock} = Enum.min_by(levels, fn {id, stock} -> {stock, id} end)
      Map.update!(levels, id, &(&1 + 1))
    end)
    |> Map.new(fn {id, stock} -> {id, stock - levels[id]} end)
  end

  @doc "Tells open pages about the new stock of delivered products."
  def broadcast_received(products) do
    for %Product{deleted_at: nil} = product <- products,
        do: notify_subscribers({:ok, product}, :product_updated)

    :ok
  end

  @doc """
  Deletes a product.

  ## Examples

      iex> delete_product(product)
      {:ok, %Product{}}

      iex> delete_product(product)
      {:error, %Ecto.Changeset{}}

  """
  def delete_product(%Product{} = product) do
    product
    |> Ecto.Changeset.change(deleted_at: DateTime.utc_now(:second))
    |> Repo.update()
    |> log_event("deleted", product)
    |> notify_subscribers(:product_deleted)
  end

  @purge_after_minutes 10

  @doc "How long a deleted product can be restored."
  def purge_after_minutes, do: @purge_after_minutes

  @doc """
  Brings back a product deleted less than #{@purge_after_minutes} minutes ago, if the
  catalogue has room for it.
  """
  def restore_product(id) do
    with {:ok, id} <- cast_id(id),
         %Product{deleted_at: %DateTime{}} = product <- Repo.get(Product, id),
         false <- catalogue_full?() do
      product
      |> Ecto.Changeset.change(deleted_at: nil)
      |> Repo.update()
      |> log_event("restored", product)
      |> notify_subscribers(:product_created)
    else
      true -> {:error, :catalogue_full}
      _ -> {:error, :not_found}
    end
  end

  @doc "Deletes for good the products deleted more than `minutes` ago, with their sales."
  def purge_deleted(minutes \\ @purge_after_minutes) do
    cutoff = DateTime.add(DateTime.utc_now(), -minutes, :minute)
    {count, _} = Repo.delete_all(from(p in Product, where: p.deleted_at < ^cutoff))
    count
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking product changes.

  ## Examples

      iex> change_product(product)
      %Ecto.Changeset{data: %Product{}}

  """
  def change_product(%Product{} = product, attrs \\ %{}) do
    product |> Repo.preload(:variants) |> Product.changeset(attrs)
  end

  defp announce(result, "created", before),
    do: result |> log_event("created", before) |> notify_subscribers(:product_created)

  defp announce(result, "updated", before),
    do: result |> log_event("updated", before) |> notify_subscribers(:product_updated)

  # the feed gets every event; the history gets each state the product was in
  defp log_event({:ok, product} = result, kind, before) do
    changes =
      if kind in ["updated", "restocked"], do: ActivityFeed.changes(before, product), else: %{}

    ActivityFeed.product_event(kind, product, changes)

    if kind != "deleted" and (kind != "updated" or changes != %{}),
      do: History.log(product, kind, changes)

    result
  end

  defp log_event(error, _kind, _before), do: error

  defp notify_subscribers({:ok, product}, event) do
    Phoenix.PubSub.broadcast(ClothingStore.PubSub, "products", {event, product})
    {:ok, product}
  end

  defp notify_subscribers(error, _event), do: error
end
