defmodule ClothingStore.TransactionsTest do
  use ClothingStore.DataCase, async: true

  import ClothingStore.ProductsFixtures
  import ClothingStore.TransactionsFixtures

  alias ClothingStore.{Products, Transactions}

  @today ~D[2026-10-06]

  test "monthly_sales/2 lists every month in the window, oldest first, with zeros for quiet months" do
    shirt = product_fixture(%{price: "20.00"})
    sale_fixture([{shirt, 2}], ~U[2026-10-01 08:00:00Z])
    sale_fixture([{shirt, 1}], ~U[2026-10-05 18:00:00Z])
    sale_fixture([{shirt, 1}], ~U[2026-08-31 23:59:59Z])
    # before the window
    sale_fixture([{shirt, 5}], ~U[2026-07-31 23:59:59Z])

    assert [aug, sep, oct] = Transactions.monthly_sales(3, @today)

    assert aug.month == ~D[2026-08-01] and aug.count == 1
    assert Decimal.equal?(aug.revenue, 20)
    assert sep.month == ~D[2026-09-01] and sep.count == 0
    assert Decimal.equal?(sep.revenue, 0)
    assert oct.count == 2
    assert Decimal.equal?(oct.revenue, 60)
  end

  test "revenue_by_category/1 sums line items per category, largest first" do
    shirt = product_fixture(%{category: "Shirts & Tops", price: "20.00"})
    shoe = product_fixture(%{category: "Shoes", price: "100.00"})
    sale_fixture([{shirt, 3}, {shoe, 1}], ~U[2026-10-02 10:00:00Z])
    sale_fixture([{shoe, 5}], ~U[2025-01-01 10:00:00Z])

    assert [{"Shoes", shoes}, {"Shirts & Tops", shirts}] =
             Transactions.revenue_by_category(~U[2026-01-01 00:00:00Z])

    assert Decimal.equal?(shoes, 100)
    assert Decimal.equal?(shirts, 60)
  end

  test "list_bestsellers/2 ranks products by units sold, ever or in one month" do
    shirt = product_fixture()
    shoe = product_fixture()
    sale_fixture([{shirt, 2}, {shoe, 1}], ~U[2026-10-31 23:59:59Z])
    sale_fixture([{shoe, 5}], ~U[2026-09-30 23:59:59Z])

    assert [{%{id: shoe_id}, 6}, {%{id: shirt_id}, 2}] = Transactions.list_bestsellers(3)
    assert {shoe_id, shirt_id} == {shoe.id, shirt.id}

    assert [{%{id: ^shirt_id}, 2}, {%{id: ^shoe_id}, 1}] =
             Transactions.list_bestsellers(3, ~D[2026-10-15])

    assert [{%{id: ^shoe_id}, 5}] = Transactions.list_bestsellers(3, ~D[2026-09-01])
  end

  test "Products.stock_alerts/0 counts sold-out and low products separately" do
    for stock <- [0, 0, 1, 5, 6, 40], do: product_fixture(%{stock: stock})

    assert Products.stock_alerts() == %{out: 2, low: 2}
  end

  test "page_transactions/3 pages newest first, clamps the page and filters by month" do
    shirt = product_fixture(%{price: "10.00"})

    for day <- 1..25 do
      sale_fixture([{shirt, 1}], DateTime.new!(Date.new!(2026, 9, day), ~T[12:00:00], "Etc/UTC"))
    end

    sale_fixture([{shirt, 3}], ~U[2026-10-02 12:00:00Z])

    first = Transactions.page_transactions(nil, 1, 20)
    assert first.total_entries == 26 and first.total_pages == 2
    assert length(first.entries) == 20
    assert hd(first.entries).inserted_at == ~U[2026-10-02 12:00:00Z]
    assert Decimal.equal?(first.revenue, 280)

    assert %{page: 2, entries: last_page} = Transactions.page_transactions(nil, 99, 20)
    assert length(last_page) == 6

    october = Transactions.page_transactions(~D[2026-10-01], 1, 20)
    assert october.total_entries == 1
    assert [%{products_transactions: [%{quantity: 3, product: %{id: id}}]}] = october.entries
    assert id == shirt.id

    assert %{~D[2026-09-01] => %{count: 25}, ~D[2026-10-01] => %{count: 1}} =
             Transactions.month_totals([~D[2026-09-01], ~D[2026-10-01]])
  end

  test "daily_units/3 lists every day of the window with the product's units" do
    shirt = product_fixture()
    other = product_fixture()
    sale_fixture([{shirt, 3}, {other, 7}], ~U[2026-10-05 08:00:00Z])
    sale_fixture([{shirt, 2}], ~U[2026-10-05 20:00:00Z])
    sale_fixture([{shirt, 1}], ~U[2026-10-06 09:00:00Z])
    sale_fixture([{shirt, 9}], ~U[2026-10-03 23:59:59Z])

    assert Transactions.daily_units(shirt.id, 3, ~D[2026-10-06]) ==
             [{~D[2026-10-04], 0}, {~D[2026-10-05], 5}, {~D[2026-10-06], 1}]
  end

  test "reorder_quantity/2 tops the stock up to the recent demand" do
    assert Transactions.reorder_quantity(2, 10) == 8
    assert Transactions.reorder_quantity(20, 10) == 0
  end

  test "days_of_stock_left/3 extrapolates the recent pace" do
    assert Transactions.days_of_stock_left(10, 30, 30) == 10
    assert Transactions.days_of_stock_left(1, 300, 30) == 1
    assert Transactions.days_of_stock_left(0, 5, 30) == 0
    assert Transactions.days_of_stock_left(10, 0, 30) == nil
  end
end
