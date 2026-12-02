defmodule IntegrationTests.Wiremock.BlogTest do
  @moduledoc """
  Probes the Compose WireMock `/blog` stubs.

  Thin probe — success only.

  ## Scenario 1 — get hello (success)

  WireMock returns a static json body.

  ## Scenario 2 — create post (success)

  POST echoes jsonPath fields and allocates a UUID.
  """

  use ExUnit.Case, async: false

  @moduletag :integration

  alias IntegrationTests.Support.Wiremock

  @attrs %{
    create_path: "/blog/posts",
    hello_path: "/blog/hello"
  }

  describe "given wiremock blog stubs are loaded (successful scenarios)" do
    test "when get /blog/hello, then it returns ok" do
      assert %{"message" => "ok"} = Wiremock.get!(@attrs.hello_path)
    end

    test "when post /blog/posts with valid body, then it creates a post" do
      assert %{status: 201, body: body} =
               Wiremock.post!(@attrs.create_path, %{
                 "title" => "first post",
                 "body" => "hello from exunit",
                 "tags" => ["wiremock", "sample"],
                 "metadata" => %{"src" => "exunit"}
               })

      assert %{
               "title" => "first post",
               "body" => "hello from exunit",
               "tags" => ["wiremock", "sample"],
               "id" => id
             } = body

      assert is_binary(id)
    end
  end
end
