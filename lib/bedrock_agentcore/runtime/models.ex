defmodule BedrockAgentcore.Runtime.Models do
  @moduledoc false

  @type ping_status :: :healthy | :healthy_busy

  @session_header "X-Amzn-Bedrock-AgentCore-Runtime-Session-Id"
  @request_id_header "X-Amzn-Bedrock-AgentCore-Runtime-Request-Id"
  @access_token_header "WorkloadAccessToken"
  @oauth2_callback_url_header "OAuth2CallbackUrl"
  @authorization_header "Authorization"
  @custom_header_prefix "X-Amzn-Bedrock-AgentCore-Runtime-Custom-"

  @task_action_ping_status "ping_status"
  @task_action_job_status "job_status"
  @task_action_force_healthy "force_healthy"
  @task_action_force_busy "force_busy"
  @task_action_clear_forced_status "clear_forced_status"

  def session_header, do: @session_header
  def request_id_header, do: @request_id_header
  def access_token_header, do: @access_token_header
  def oauth2_callback_url_header, do: @oauth2_callback_url_header
  def authorization_header, do: @authorization_header
  def custom_header_prefix, do: @custom_header_prefix

  def task_action_ping_status, do: @task_action_ping_status
  def task_action_job_status, do: @task_action_job_status
  def task_action_force_healthy, do: @task_action_force_healthy
  def task_action_force_busy, do: @task_action_force_busy
  def task_action_clear_forced_status, do: @task_action_clear_forced_status

  @spec ping_status_to_string(ping_status()) :: String.t()
  def ping_status_to_string(:healthy), do: "Healthy"
  def ping_status_to_string(:healthy_busy), do: "HealthyBusy"

  @spec parse_ping_status(String.t() | atom()) :: ping_status() | nil
  def parse_ping_status("Healthy"), do: :healthy
  def parse_ping_status("HealthyBusy"), do: :healthy_busy
  def parse_ping_status(:healthy), do: :healthy
  def parse_ping_status(:healthy_busy), do: :healthy_busy
  def parse_ping_status(_), do: nil
end
