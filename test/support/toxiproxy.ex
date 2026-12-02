defmodule IntegrationTests.Support.Toxiproxy do
  @moduledoc """
  HTTP client for Shopify Toxiproxy in ExUnit (no `toxiproxy_ex`).

  Proxies (`docker/toxiproxy.json`):

  - `postgres` — container `15432` → `db:5432` (host: `TOXIPROXY_POSTGRES_PORT`, default `15433`)
  - `rabbitmq` — container `25672` → `rabbitmq:5672` (host: `TOXIPROXY_RABBITMQ_PORT`, default `25673`)

  See `.cursor/rules/toxiproxy-chaos-testing.mdc`.
  """

  alias Ecto.Adapters.SQL.Sandbox
  alias IntegrationTests.Repo

  @postgres_proxy "postgres"
  @rabbitmq_proxy "rabbitmq"
  @postgres_listen 15_432
  @rabbitmq_listen 25_672
  @default_api "http://localhost:8475"

  @doc "Toxiproxy HTTP API base URL (`TOXIPROXY_URL` or host default)."
  @spec api_url() :: String.t()
  def api_url, do: System.get_env("TOXIPROXY_URL") || @default_api

  @doc "Host-mapped Postgres listen port for Repo chaos (`TOXIPROXY_POSTGRES_PORT`)."
  @spec postgres_host_port() :: pos_integer()
  def postgres_host_port do
    String.to_integer(System.get_env("TOXIPROXY_POSTGRES_PORT", "15433"))
  end

  @doc "Returns true when the Toxiproxy API answers `/version`."
  @spec available?() :: boolean()
  def available? do
    match?({:ok, _}, request(:get, "/version"))
  end

  @doc "Returns true when `Repo` is configured on the Toxiproxy Postgres host port."
  @spec proxied_repo?() :: boolean()
  def proxied_repo? do
    :integration_tests
    |> Application.fetch_env!(Repo)
    |> Keyword.get(:port, 5432) == postgres_host_port()
  end

  @doc "Ensures Postgres + RabbitMQ proxies exist, are enabled, and have no toxics. Raises if API is down."
  @spec ensure_proxy!() :: :ok
  def ensure_proxy! do
    unless available?(), do: raise("toxiproxy API unreachable at #{api_url()}")

    ensure_named_proxy!(@postgres_proxy, "0.0.0.0:#{@postgres_listen}", "db:5432")
    ensure_named_proxy!(@rabbitmq_proxy, "0.0.0.0:#{@rabbitmq_listen}", "rabbitmq:5672")
    reset!()
  end

  @doc "Resets all proxies and toxics via `POST /reset`."
  @spec reset!() :: :ok
  def reset! do
    {:ok, _} = request(:post, "/reset", "")
    :ok
  end

  @doc """
  Disables the Postgres proxy for `fun/0`, then re-enables it and reclaims the
  sandbox owner in `owner_agent`.

  `fun/0` runs against a plain-pool `Repo` (`put_dynamic_repo/1`) so the cut
  surfaces as `DBConnection.ConnectionError`. Reclaim rolls back the sandbox
  transaction — use `Sandbox.unboxed_run/2` for rows that must survive.
  """
  @spec with_postgres_down(pid(), (-> result)) :: result when result: var
  def with_postgres_down(owner_agent, fun)
      when is_pid(owner_agent) and is_function(fun, 0) do
    unless proxied_repo?() do
      raise("""
      Repo must use toxiproxy host port #{postgres_host_port()} \
      (POSTGRES_PORT=#{postgres_host_port()} and proxy `#{@postgres_proxy}`)
      """)
    end

    set_enabled!(@postgres_proxy, false)

    {:ok, down_repo} =
      Repo.start_link(
        name: nil,
        pool: DBConnection.ConnectionPool,
        pool_size: 1,
        queue_target: 50,
        queue_interval: 50
      )

    previous_repo = Repo.put_dynamic_repo(down_repo)

    try do
      fun.()
    after
      Repo.put_dynamic_repo(previous_repo)
      Supervisor.stop(down_repo)
      set_enabled!(@postgres_proxy, true)
      reset!()
      reclaim_sandbox!(owner_agent)
    end
  end

  @doc """
  Disables the RabbitMQ proxy for `fun/0`, then re-enables and resets.

  Point the AMQP client at host port `TOXIPROXY_RABBITMQ_PORT` (default `25673`) first.
  """
  @spec with_rabbitmq_down((-> result)) :: result when result: var
  def with_rabbitmq_down(fun) when is_function(fun, 0) do
    set_enabled!(@rabbitmq_proxy, false)

    try do
      fun.()
    after
      set_enabled!(@rabbitmq_proxy, true)
      reset!()
    end
  end

  @doc "Starts a shared sandbox owner, retrying while Postgres recovers through the proxy. Raises on timeout."
  @spec start_shared_owner!() :: pid()
  def start_shared_owner! do
    start_owner_with_retry!()
  end

  @doc "Stops the current sandbox owner (if alive) and starts a fresh shared owner."
  @spec reclaim_sandbox!(pid()) :: :ok
  def reclaim_sandbox!(owner_agent) when is_pid(owner_agent) do
    owner = Agent.get(owner_agent, & &1)
    stop_owner(owner)
    pid = start_owner_with_retry!()
    Agent.update(owner_agent, fn _ -> pid end)
    :ok
  end

  defp ensure_named_proxy!(name, listen, upstream)
       when is_binary(name) and is_binary(listen) and is_binary(upstream) do
    case request(:get, "/proxies/#{name}") do
      {:ok, _} ->
        {:ok, _} =
          request(
            :post,
            "/proxies/#{name}",
            JSON.encode!(%{enabled: true, listen: listen, upstream: upstream})
          )

        :ok

      {:error, _} ->
        {:ok, _} =
          request(
            :post,
            "/proxies",
            JSON.encode!(%{
              name: name,
              listen: listen,
              upstream: upstream,
              enabled: true
            })
          )

        :ok
    end
  end

  defp set_enabled!(proxy, enabled) when is_binary(proxy) and is_boolean(enabled) do
    {:ok, _} = request(:post, "/proxies/#{proxy}", JSON.encode!(%{enabled: enabled}))
    :ok
  end

  defp start_owner_with_retry!(attempts \\ 80)

  defp start_owner_with_retry!(0),
    do: raise("postgres did not recover through toxiproxy")

  defp start_owner_with_retry!(attempts) do
    case start_owner() do
      {:ok, pid} when is_pid(pid) ->
        pid

      _ ->
        # Short reclaim poll while Postgres recovers through the proxy.
        Process.sleep(50)
        start_owner_with_retry!(attempts - 1)
    end
  end

  defp start_owner do
    {:ok, Sandbox.start_owner!(Repo, shared: true)}
  rescue
    e -> {:error, e}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  defp stop_owner(pid) when is_pid(pid) do
    if Process.alive?(pid), do: Sandbox.stop_owner(pid)
  catch
    :exit, _ -> :ok
  end

  defp request(method, path, body \\ nil) do
    url = api_url() <> path

    opts = [headers: [{"content-type", "application/json"}], receive_timeout: 2_000]

    result =
      case method do
        :get -> Req.get(url, opts)
        :post -> Req.post(url, Keyword.put(opts, :body, body || ""))
      end

    case result do
      {:ok, %{status: code, body: resp}} when code in 200..299 ->
        {:ok, resp}

      {:ok, %{status: code, body: resp}} ->
        {:error, {:http, code, resp}}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
