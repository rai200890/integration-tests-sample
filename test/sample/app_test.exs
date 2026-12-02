defmodule IntegrationTests.Sample.AppTest do
  @moduledoc """
  Sample suite against the Compose `app` front door.

  Thin probe — success only.

  ## Scenario 1 — health (success)

  App returns plain `ok`.

  ## Scenario 2 — proxy to wiremock (success)

  `/api/blog/hello` is reverse-proxied to WireMock.
  """

  use ExUnit.Case, async: false

  @moduletag :integration

  @attrs %{
    health_path: "/health",
    hello_path: "/api/blog/hello"
  }

  describe "given sample app is up (successful scenarios)" do
    test "when get /health, then it returns ok" do
      assert %{status: 200, body: body} = Req.get!(app_url(@attrs.health_path))
      assert body =~ "ok"
    end

    test "when get /api/blog/hello, then app proxies wiremock" do
      assert %{"message" => "ok"} = Req.get!(app_url(@attrs.hello_path)).body
    end
  end

  defp app_url(path) do
    Application.fetch_env!(:integration_tests, :app_url) <> path
  end
end
