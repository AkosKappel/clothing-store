defmodule ClothingStoreWeb.PurchaseOrderController do
  @moduledoc "The writes of the purchase order pages, posted here so nginx rate-limits them."
  use ClothingStoreWeb, :controller

  alias ClothingStore.Purchasing

  def create(conn, params) do
    case Purchasing.create_order(params["quantities"] || %{}) do
      {:ok, order} ->
        conn
        |> put_flash(:info, gettext("Order #%{id} was placed.", id: order.id))
        |> redirect(to: ~p"/purchase_orders")

      {:error, reason} ->
        conn
        |> put_flash(:error, create_error(reason))
        |> redirect(to: ~p"/purchase_orders/new")
    end
  end

  def receive(conn, %{"id" => id}) do
    case Purchasing.receive_order(id) do
      {:ok, order} ->
        conn
        |> put_flash(
          :info,
          gettext("Order #%{id} was delivered and added to the stock.", id: order.id)
        )
        |> redirect(to: ~p"/purchase_orders")

      {:error, :not_open} ->
        not_open(conn)
    end
  end

  def cancel(conn, %{"id" => id}) do
    case Purchasing.cancel_order(id) do
      {:ok, order} ->
        conn
        |> put_flash(:info, gettext("Order #%{id} was cancelled.", id: order.id))
        |> redirect(to: ~p"/purchase_orders")

      {:error, :not_open} ->
        not_open(conn)
    end
  end

  defp not_open(conn) do
    conn
    |> put_flash(:error, gettext("That order was already delivered or cancelled."))
    |> redirect(to: ~p"/purchase_orders")
  end

  defp create_error(:empty), do: gettext("Enter a quantity for at least one product.")

  defp create_error(:invalid),
    do:
      gettext(
        "The order wasn't placed: quantities must be whole numbers up to %{max}, for products that are still in the catalogue.",
        max: Purchasing.max_quantity()
      )

  defp create_error(:too_many_open),
    do:
      gettext("There can be %{max} open orders at once. Book or cancel one first.",
        max: Purchasing.max_open_orders()
      )
end
