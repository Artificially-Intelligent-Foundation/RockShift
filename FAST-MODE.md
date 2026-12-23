# Fast mode

In **Settings > Model**, choose **Fast** under **Model speed**. A separate reasoning level selected in the Agent menu takes precedence. Select the **Reasoning format** supported by the provider; an unsupported format may cause the provider to reject a request.

Fast mode uses a shorter planner prompt and requests the lowest configured reasoning level when supported. It races three remote planner requests or two local requests, then uses the first response with visible text or a complete tool call and cancels the others. Providers can charge for cancelled requests. A busy local model server can slow down when requests run in parallel. Set `raceRequests` to a value from 1 to 4 in the provider configuration, or set `raceDelayMs` to space out backup requests.

Planner screenshots are limited to 960 pixels wide and use JPEG quality 60 on macOS. Screenshots whose OCR text includes pixel coordinates retain their original dimensions. Smaller images can make fine text harder to read. Realtime video uses its provider's frame rate settings.

In Fast mode, `wait_for` waits up to two seconds before returning a pending result. A later action in the same app waits for the planner to reconsider if the condition was not met; observation is still allowed. A slow vision request is cancelled at the deadline. A native screen or accessibility read already in progress can finish after the deadline. Balanced and Thorough use longer waits.

Command-bar runs have no default turn limit. They can pause after repeated failures or unchanged actions. Explicit limits on external API tasks still apply.
