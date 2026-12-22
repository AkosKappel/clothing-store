defmodule ClothingStore.PurchasingTest do
  # not async: deliveries are broadcast on shared topics
  use ClothingStore.DataCase, async: false

  import ClothingStore.ProductsFixtures
  import ClothingStore.TransactionsFixtures

  alias ClothingStore.{ActivityFeed, Products, Purchasing}

  defp suggestion(product),
    do: Enum.find(Purchasing.suggestions(), &(&1.product.id == product.id))

  defp stock(product), do: Products.get_product!(product.id).stock

  describe "suggestions/0" do
    test "cover another 30 days of sales, less what is on the way" do
      product = product_fixture(stock: 13)
      sale_fixture([{product, 20}])
      sale_fixture([{product, 50}], DateTime.add(DateTime.utc_now(:second), -40, :day))

      assert %{sold: 20, incoming: 0, suggested: 7} = suggestion(product)

      {:ok, order} = Purchasing.create_order(%{to_string(product.id) => "5"})
      assert %{incoming: 5, suggested: 2} = suggestion(product)

      {:ok, _} = Purchasing.cancel_order(order.id)
      assert %{incoming: 0, suggested: 7} = suggestion(product)
    end

    test "top up products low on stock even without recent sales" do
      product = product_fixture(stock: 0)
      assert %{sold: 0, suggested: 10} = suggestion(product)

      {:ok, _} = Purchasing.create_order(%{product.id => 10})
      assert %{suggested: 0} = suggestion(product)
      assert %{suggested: 0} = suggestion(product_fixture(stock: 6))
    end
  end

  describe "create_order/1" do
    test "leaves out products without a quantity" do
      [shirt, jeans] = [product_fixture(title: "Shirt"), product_fixture(title: "Jeans")]

      {:ok, order} =
        Purchasing.create_order(%{"#{shirt.id}" => "4", "#{jeans.id}" => ""})

      assert [%{quantity: 4, product_id: id}] = order.items
      assert id == shirt.id
      assert stock(shirt) == 42
    end

    test "refuses an empty order and bad quantities or products" do
      id = to_string(product_fixture().id)

      assert {:error, :empty} = Purchasing.create_order(%{})
      assert {:error, :empty} = Purchasing.create_order(%{id => "0"})

      for quantities <- [
            %{id => "-1"},
            %{id => "1001"},
            %{id => "many"},
            %{id => ["1"]},
            %{"0" => "1"},
            %{"x" => "1"},
            %{id => "1", "0#{id}" => "1"},
            # more entries than the catalogue can have products
            Map.new(1..Products.max_products(), &{"x#{&1}", ""}) |> Map.put(id, "1"),
            "text"
          ],
          do: assert({:error, :invalid} = Purchasing.create_order(quantities))

      assert Purchasing.page_orders(1, 20).total_entries == 0
    end

    test "limits how many orders are open at once" do
      id = to_string(product_fixture().id)
      for _ <- 1..Purchasing.max_open_orders(), do: {:ok, _} = Purchasing.create_order(%{id => 1})

      assert {:error, :too_many_open} = Purchasing.create_order(%{id => 1})
    end
  end

  describe "receive_order/1" do
    test "adds the items to the stock once and records it" do
      product = product_fixture(stock: 2)
      {:ok, order} = Purchasing.create_order(%{product.id => 5})
      Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")

      assert {:ok, %{status: "received", closed_at: %DateTime{}}} =
               Purchasing.receive_order(order.id)

      assert stock(product) == 7
      assert_receive {:product_updated, %{stock: 7}}

      assert %{kind: "delivery", data: %{"units" => 5, "products" => 1}} =
               hd(ActivityFeed.recent())

      assert %{action: "restocked", changes: %{"stock" => [2, 7]}} =
               hd(Products.History.list_versions(product.id))

      assert {:error, :not_open} = Purchasing.receive_order(order.id)
      assert {:error, :not_open} = Purchasing.cancel_order(order.id)
      assert stock(product) == 7
    end

    test "fills up the emptiest sizes, which keep adding up to the stock" do
      product =
        product_fixture(
          variants: [%{size: "S", stock: 0}, %{size: "M", stock: 6}, %{size: "L", stock: 1}]
        )

      {:ok, order} = Purchasing.create_order(%{product.id => 6})
      {:ok, _} = Purchasing.receive_order(order.id)

      product = Products.get_product!(product.id)
      assert Enum.map(product.variants, &{&1.size, &1.stock}) == [{"S", 4}, {"M", 6}, {"L", 3}]
      assert product.stock == 13
    end

    test "a cancelled or unknown order changes nothing" do
      product = product_fixture(stock: 2)
      {:ok, order} = Purchasing.create_order(%{product.id => 5})
      {:ok, %{status: "cancelled"}} = Purchasing.cancel_order(order.id)

      for id <- [order.id, order.id + 1, "x", "99999999999999999999"],
          do: assert({:error, :not_open} = Purchasing.receive_order(id))

      assert stock(product) == 2
    end

    test "an edit opened before the delivery can't overwrite the new stock" do
      product = product_fixture(stock: 2)
      {:ok, order} = Purchasing.create_order(%{product.id => 5})
      {:ok, _} = Purchasing.receive_order(order.id)

      assert {:error, _changeset} = Products.update_product(product, %{stock: 3})
      assert stock(product) == 7
    end

    test "a product deleted meanwhile has the delivery when the delete is undone" do
      product = product_fixture(stock: 2)
      {:ok, order} = Purchasing.create_order(%{product.id => 5})
      {:ok, _} = Products.delete_product(product)
      Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")

      {:ok, _} = Purchasing.receive_order(order.id)
      refute_receive {:product_updated, _}, 50

      {:ok, _} = Products.restore_product(product.id)
      assert stock(product) == 7
    end
  end
end
