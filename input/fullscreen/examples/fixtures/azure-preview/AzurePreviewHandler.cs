using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

// Local responses for the real Azure DevOps manager UI. No requests leave this handler.
public sealed class AzurePreviewHandler : HttpMessageHandler
{
    private static readonly object[] Items =
    {
        WorkItem(184, "Ship the release dashboard", "Doing", "Active", "Mira Chen",
            "Show in-progress and completed deployments. Link each deployment to its validation run."),
        WorkItem(183, "Cache deployment packages", "Ready", "New", "Sam Ortiz",
            "Reuse signed artifacts between build and staging. Invalidate the cache when dependencies change."),
        WorkItem(182, "Add a rollback checklist", "Done", "Closed", "Nadia Shah",
            "Verify recovery against the previous release before enabling production promotion."),
        WorkItem(181, "Document the canary signals", "Doing", "Active", "Sam Ortiz",
            "Track error rate and p95 latency during the initial rollout."),
        WorkItem(180, "Validate the staging smoke test", "Doing", "Active", "Nadia Shah", "Exercise deployment and rollback.", "Task")
    };

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        string path = request.RequestUri.AbsolutePath.ToLowerInvariant();
        object response = new { value = Array.Empty<object>() };

        if (path.EndsWith("/workitemboardsnapshot"))
        {
            string query = Uri.UnescapeDataString(request.RequestUri.Query);
            response = query.Contains("StateCategory", StringComparison.Ordinal)
                ? (object)new
                {
                    value = new[] { VelocityPoint(19, "Proposed", 5), VelocityPoint(23, "Completed", 1),
                        VelocityPoint(27, "Completed", 3), VelocityPoint(27, "InProgress", 2) }
                }
                : new
                {
                    value = Enumerable.Range(0, 9).SelectMany(day => new[]
                    {
                        FlowPoint(day + 19, "Ready", Math.Max(0, 5 - day)),
                        FlowPoint(day + 19, "Doing", Math.Min(day, 2)),
                        FlowPoint(day + 19, "Done", Math.Max(0, day - 4))
                    })
                };
        }
        else if (path.EndsWith("/boards"))
            response = new { value = new[] { new { id = "release-board", name = "Release stories" } } };
        else if (path.EndsWith("/boards/release-board"))
            response = new
            {
                columns = new[] { Lane("Ready", "New"), Lane("Doing", "Active"), Lane("Done", "Closed") },
                fields = new { columnField = new { referenceName = "WEF_release.Column" } }
            };
        else if (path.EndsWith("/teamsettings"))
            response = new { bugsBehavior = "asTasks", workingDays = new[] { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday" } };
        else if (path.EndsWith("/capacities"))
            response = new { teamMembers = new[] { new { activities = new[] { new { capacityPerDay = 3 } } } } };
        else if (path.EndsWith("/workitemtypes"))
            response = new { value = new[] { new { name = "User Story" }, new { name = "Task" } } };
        else if (path.EndsWith("/workitemtypecategories/microsoft.bugcategory"))
            response = new { workItemTypes = new[] { new { name = "Bug" } } };
        else if (path.EndsWith("/teamfieldvalues"))
            response = new { defaultValue = "Atlas", values = new[] { new { value = "Atlas", includeChildren = true } } };
        else if (path.EndsWith("/teamsettings/iterations"))
            response = new
            {
                value = new[] { new { id = "release-4", name = "Release 4", path = "Atlas\\Release 4",
                    attributes = new { startDate = "2026-10-19T00:00:00Z", finishDate = "2026-10-30T00:00:00Z" } } }
            };
        else if (path.EndsWith("/states"))
            response = new
            {
                value = new[] { new { name = "New", category = "Proposed" },
                    new { name = "Active", category = "InProgress" }, new { name = "Closed", category = "Completed" } }
            };
        else if (path.EndsWith("/backlogs"))
            response = new
            {
                value = new[] { new { id = "release-stories", name = "Release stories", type = "requirement",
                    workItemTypes = new[] { new { name = "User Story" } } } }
            };
        else if (path.Contains("/backlogs/"))
            response = new { workItems = new[] { 183, 184, 181, 182 }.Select(id => new { target = new { id } }) };
        else if (path.EndsWith("/pullrequests"))
            response = new { value = new[] { PullRequest(52, "Wire up the release health gate"), PullRequest(51, "Publish the smoke-test report") } };
        else if (path.Contains("/pullrequests/") && int.TryParse(path.Split('/').Last(), out int pull))
            response = PullRequest(pull, pull == 52 ? "Wire up the release health gate" : "Publish the smoke-test report");
        else if (path.EndsWith("/wiql"))
        {
            using var requestBody = JsonDocument.Parse(await request.Content.ReadAsStringAsync(token));
            string query = requestBody.RootElement.GetProperty("query").GetString();
            int[] ids = query.Contains("= 'Task'", StringComparison.Ordinal) ? new[] { 180 }
                : query.Contains("'User Story'", StringComparison.Ordinal) ? new[] { 184, 183, 182, 181 }
                : new[] { 184, 183, 182, 181, 180 };
            response = new { asOf = "2026-10-24T11:00:00Z", workItems = ids.Select(id => new { id }) };
        }
        else if (path.EndsWith("/workitemsbatch"))
        {
            using var batch = JsonDocument.Parse(await request.Content.ReadAsStringAsync(token));
            response = new { value = batch.RootElement.GetProperty("ids").EnumerateArray()
                .Select(id => 184 - id.GetInt32()).Where(index => index >= 0 && index < Items.Length).Select(index => Items[index]).ToArray() };
        }
        else if (path.EndsWith("/comments"))
            response = new { comments = new[] { new { text = "Staging rollout verified.", createdBy = new { displayName = "Nadia Shah" } } } };
        else if (path.Contains("/wit/workitems/") && int.TryParse(path.Split('/').Last(), out int id) && id >= 180 && id <= 184)
            response = Items[184 - id];
        else if (path.EndsWith("/build/builds"))
            response = new
            {
                value = new[]
                {
                    Run(412, "Release validation", "failed", "10"),
                    Run(411, "Release validation", "succeeded", "09"),
                    Run(410, "Staging deployment", "succeeded", "08")
                }
            };
        else if (path.EndsWith("/timeline"))
            response = new { records = new[] { Timeline("stage", null, "Stage", "Validate release", 1),
                Timeline("job", "stage", "Job", "Windows smoke test", 2),
                Timeline("task", "job", "Task", "Run health probes", 3) } };
        else if (path.EndsWith("/artifacts"))
            response = new { value = new[] { new { name = "health-report", resource = new { } } } };
        else if (path.Contains("/build/builds/") && int.TryParse(path.Split('/').Last(), out int build))
            response = Run(build, build == 410 ? "Staging deployment" : "Release validation",
                build == 412 ? "failed" : "succeeded", "10");

        return new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent(JsonSerializer.Serialize(response), Encoding.UTF8, "application/json")
        };
    }

    private static object Lane(string name, string state) =>
        new { name, stateMappings = new Dictionary<string, string> { ["User Story"] = state } };

    private static object WorkItem(int id, string title, string lane, string state, string owner, string description, string type = "User Story") =>
        new
        {
            id,
            rev = 1,
            fields = new Dictionary<string, object>
            {
                ["System.Title"] = title,
                ["System.WorkItemType"] = type,
                ["System.State"] = state,
                ["System.AssignedTo"] = new { displayName = owner },
                ["System.Description"] = description,
                ["System.AreaPath"] = "Atlas",
                ["Microsoft.VSTS.Scheduling.StoryPoints"] = 3,
                ["Microsoft.VSTS.Scheduling.OriginalEstimate"] = 4,
                ["System.IterationPath"] = "Atlas\\Release 4",
                ["WEF_release.Column"] = lane
            }
        };

    private static object FlowPoint(int day, string column, int count) =>
        new { DateValue = $"2026-10-{day:00}T00:00:00Z", ColumnName = column, Count = count };

    private static object VelocityPoint(int day, string category, int count) =>
        new { DateValue = $"2026-10-{day:00}T00:00:00Z",
            Iteration = new { IterationPath = "Atlas\\Release 4" }, StateCategory = category, Count = count };

    private static object PullRequest(int id, string title) =>
        new { pullRequestId = id, title, status = "active", repository = new { id = "atlas", name = "Atlas" },
            sourceRefName = "refs/heads/feature/health-gate", targetRefName = "refs/heads/main",
            createdBy = new { displayName = "Mira Chen" }, reviewers = new[] { new { displayName = "Sam Ortiz", vote = 10 } } };

    private static object Timeline(string id, string parentId, string type, string name, int order) =>
        new { id, parentId, type, name, order, state = "completed", result = order == 3 ? "failed" : "succeeded",
            startTime = "2026-10-24T10:00:00Z", finishTime = "2026-10-24T10:02:00Z", workerName = "Atlas CI" };

    private static object Run(int id, string name, string result, string hour) =>
        new
        {
            id,
            buildNumber = $"20261024.{id}",
            definition = new { name },
            sourceBranch = "refs/heads/main",
            status = "completed",
            result,
            startTime = $"2026-10-24T{hour}:00:00Z",
            finishTime = $"2026-10-24T{hour}:02:00Z"
        };
}
