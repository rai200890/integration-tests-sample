defmodule IntegrationTests.Support.Wiremock do
  @moduledoc """
  Thin Req helpers for WireMock blog stubs.
  """

  @doc "Configured WireMock base URL (`:wiremock_url`)."
  @spec base_url() :: String.t()
  def base_url do
    Application.fetch_env!(:integration_tests, :wiremock_url)
  end

  @doc "GET `path` against WireMock and return the decoded body. Raises on HTTP/transport failure."
  @spec get!(String.t()) :: term()
  def get!(path) do
    Req.get!(base_url() <> path).body
  end

  @doc "POST JSON `body` to `path`. Raises on HTTP/transport failure."
  @spec post!(String.t(), map()) :: %{status: integer(), body: term()}
  def post!(path, body) do
    response = Req.post!(base_url() <> path, json: body)
    %{status: response.status, body: response.body}
  end
end
