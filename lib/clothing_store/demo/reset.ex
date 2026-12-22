defmodule ClothingStore.Demo.Reset do
  @moduledoc """
  Puts the demo back to its seed state: every product, transaction and user
  goes, as do uploaded photos, the seeds run again, and open pages are told to reload.
  """
  require Logger
  import Ecto.Query

  alias ClothingStore.Products.Photos
  alias ClothingStore.Repo
  alias ClothingStore.Users.UserToken

  @doc """
  Resets the demo. TRUNCATE and the seeds share one transaction, so a failing
  seed rolls everything back and raises; the old data stays in place.
  """
  # seeds_path is the release's own priv/repo/seeds.exs (or a test's file), never user input
  # sobelow_skip ["RCE.CodeModule"]
  def run(seeds_path \\ default_seeds_path()) do
    Logger.info("Demo reset started")
    disconnect_live_sessions()

    {:ok, _} =
      Repo.transaction(
        fn ->
          Repo.query!("""
          TRUNCATE activity_events, product_versions, purchase_order_items, purchase_orders, products_transactions, transactions, products, users_tokens, users
          RESTART IDENTITY CASCADE
          """)

          Code.eval_file(seeds_path)
        end,
        timeout: :timer.minutes(1)
      )

    Photos.clear()
    Phoenix.PubSub.broadcast(ClothingStore.PubSub, "products", :demo_reset)
    Logger.info("Demo reset finished")
    :ok
  end

  # Same as logging out: LiveViews of deleted sessions drop their socket.
  defp disconnect_live_sessions do
    from(t in UserToken, where: t.context == "session", select: t.token)
    |> Repo.all()
    |> Enum.each(fn token ->
      ClothingStoreWeb.Endpoint.broadcast(
        "users_sessions:#{Base.url_encode64(token)}",
        "disconnect",
        %{}
      )
    end)
  end

  defp default_seeds_path, do: Application.app_dir(:clothing_store, "priv/repo/seeds.exs")
end
