defmodule ClothingStoreWeb.PurchaseOrderLiveTest do
  # not async: the pages listen on shared topics
  use ClothingStoreWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import ClothingStore.ProductsFixtures
  import ClothingStore.TransactionsFixtures

  alias ClothingStore.{Products, Purchasing}

  setup :register_and_log_in_user

  test "from the suggestion to the stock", %{conn: conn} do
    product = product_fixture(title: "Linen shirt", stock: 13)
    sale_fixture([{product, 20}])
    {:ok, list, html} = live(conn, ~p"/purchase_orders")
    assert html =~ "No purchase orders yet"

    {:ok, form, _html} = live(conn, ~p"/purchase_orders/new")
    assert has_element?(form, "#quantity-#{product.id}[value='7']")

    conn = form |> form("#order-form") |> submit_form(conn)
    assert redirected_to(conn) == ~p"/purchase_orders"
    assert render(list) =~ "Linen shirt"
    assert render(list) =~ "On the way"

    [order] = Purchasing.page_orders(1, 20).entries
    {:ok, page, html} = live(recycle(conn), ~p"/products/#{product}")
    assert html =~ "7 units are on the way."
    refute html =~ "Suggested reorder"

    conn = post(recycle(conn), ~p"/purchase_orders/#{order}/receive")
    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "added to the stock"
    assert Products.get_product!(product.id).stock == 20
    assert render(list) =~ "Delivered"
    refute render(list) =~ "Cancel order"
    refute render(page) =~ "on the way"

    {:ok, _feed, html} = live(recycle(conn), ~p"/activity")
    assert html =~ "was delivered:"
    assert html =~ "7 units"
  end

  test "cancelling, and closing an order twice", %{conn: conn} do
    product = product_fixture(stock: 3)
    {:ok, order} = Purchasing.create_order(%{product.id => 5})

    conn = post(conn, ~p"/purchase_orders/#{order}/cancel")
    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "cancelled"

    conn = post(recycle(conn), ~p"/purchase_orders/#{order}/receive")
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "already"
    assert Products.get_product!(product.id).stock == 3
  end

  test "an order without quantities goes back to the form", %{conn: conn} do
    for params <- [%{}, %{quantities: "x"}, %{quantities: %{"1" => "abc"}}] do
      conn = post(conn, ~p"/purchase_orders", params)
      assert redirected_to(conn) == ~p"/purchase_orders/new"
      assert Phoenix.Flash.get(conn.assigns.flash, :error)
    end
  end

  test "visitors must log in" do
    assert redirected_to(get(build_conn(), ~p"/purchase_orders")) == ~p"/users/log_in"
    assert redirected_to(post(build_conn(), ~p"/purchase_orders")) == ~p"/users/log_in"
  end
end
