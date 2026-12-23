defmodule ClothingStoreWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :clothing_store

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  @session_options [
    store: :cookie,
    key: "_clothing_store_key",
    signing_salt: "N+R+6l9N",
    same_site: "Lax",
    secure: Application.compile_env(:clothing_store, :secure_cookies, false)
  ]

  socket "/live", Phoenix.LiveView.Socket,
    # LiveView messages are small; the adapter default (10 MB) lets one client hog memory
    websocket: [connect_info: [session: @session_options], max_frame_size: 1_000_000],
    longpoll: [connect_info: [session: @session_options]]

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :clothing_store,
    gzip: not code_reloading?,
    only: ClothingStoreWeb.static_paths(),
    # digested files the layout links (favicon-<hash>.svg, manifest-<hash>.webmanifest) don't
    # match the exact names in static_paths
    only_matching: ~w(favicon manifest)

  # uploaded product photos (ClothingStore.Products.Photos), outside the release
  plug Plug.Static, at: "/uploads", from: {ClothingStore.Products.Photos, :dir, []}

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :clothing_store
  end

  plug Phoenix.LiveDashboard.RequestLogger,
    param_key: "request_logger",
    cookie_key: "request_logger"

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint], log: {__MODULE__, :log_level, []}

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug :reject_nul_bytes
  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ClothingStoreWeb.Router

  # Postgres can't store them, so they would fail in whichever query comes first. Only scanners
  # send them: a 400, like for bytes that aren't UTF-8.
  defp reject_nul_bytes(conn, _opts) do
    if nul_byte?(conn.params), do: raise(Plug.BadRequestError), else: conn
  end

  defp nul_byte?(value) when is_binary(value), do: String.contains?(value, <<0>>)
  defp nul_byte?(values) when is_list(values), do: Enum.any?(values, &nul_byte?/1)
  defp nul_byte?(%_struct{}), do: false

  defp nul_byte?(%{} = params),
    do: Enum.any?(params, fn {key, value} -> nul_byte?(key) or nul_byte?(value) end)

  defp nul_byte?(_value), do: false

  # the Docker health check calls /health every 30 s; keep it out of the info log
  @doc false
  def log_level(%{path_info: ["health"]}), do: :debug
  def log_level(_conn), do: :info
end
