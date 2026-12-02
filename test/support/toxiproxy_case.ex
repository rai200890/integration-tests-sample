defmodule IntegrationTests.ToxiproxyCase do
  @moduledoc """
  ExUnit case for dependency failure paths via Shopify Toxiproxy.

  Requires Toxiproxy API (`TOXIPROXY_URL`, host default `http://localhost:8475`).
  Postgres chaos also needs Repo on the host proxy port
  (`POSTGRES_PORT=${TOXIPROXY_POSTGRES_PORT:-15433}`).

  Always `async: false`. See `.cursor/rules/toxiproxy-chaos-testing.mdc`.
  """

  use ExUnit.CaseTemplate

  alias IntegrationTests.Support.Toxiproxy

  using do
    quote do
      use ExUnit.Case, async: false

      @moduletag :toxiproxy

      alias IntegrationTests.Repo
      alias IntegrationTests.Support.Toxiproxy

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
    end
  end

  setup do
    if Toxiproxy.available?() do
      Toxiproxy.ensure_proxy!()
      owner = Toxiproxy.start_shared_owner!()
      {:ok, owner_agent} = Agent.start(fn -> owner end)

      on_exit(fn ->
        Toxiproxy.reset!()

        if Process.alive?(owner_agent) do
          owner = Agent.get(owner_agent, & &1)

          if is_pid(owner) and Process.alive?(owner),
            do: Ecto.Adapters.SQL.Sandbox.stop_owner(owner)

          Agent.stop(owner_agent)
        end
      end)

      {:ok, toxiproxy_owner: owner_agent}
    else
      {:skip, "toxiproxy API unreachable (TOXIPROXY_URL=#{Toxiproxy.api_url()})"}
    end
  end
end
