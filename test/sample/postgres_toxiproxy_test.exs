defmodule IntegrationTests.Sample.PostgresToxiproxyTest do
  @moduledoc """
  Sample Postgres chaos via Toxiproxy — copy this shape for dependency cuts.

  Error-only surface (proxy cut). Run with Repo through the host proxy port:
  `make test-chaos`.

  ## Scenario 1 — query with db cut (error)

  Disabling the `postgres` proxy makes `Repo.query!/1` raise a connection error.
  """

  use IntegrationTests.ToxiproxyCase

  setup do
    if Toxiproxy.proxied_repo?() do
      :ok
    else
      {:skip,
       "POSTGRES_PORT=#{Toxiproxy.postgres_host_port()} required (toxiproxy postgres host port)"}
    end
  end

  describe "given postgres proxy (error scenarios)" do
    test "when db is down, then query fails", %{toxiproxy_owner: owner} do
      assert_raise DBConnection.ConnectionError, fn ->
        Toxiproxy.with_postgres_down(owner, fn ->
          Repo.query!("SELECT 1")
        end)
      end
    end
  end
end
