defmodule ClothingStoreWeb.CurrentPath do
  @moduledoc "Assigns `:current_path` and `:current_query` in every LiveView, for the active nav link and the language links."
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [attach_hook: 4]

  def on_mount(:default, _params, _session, socket) do
    {:cont,
     attach_hook(socket, :current_path, :handle_params, fn _params, url, socket ->
       uri = URI.parse(url)
       {:cont, assign(socket, current_path: uri.path, current_query: uri.query)}
     end)}
  end
end
