using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;
using Microsoft.Crm.Sdk.Messages;

internal sealed class SyntheticSdkBoundary : IOrganizationService
{
    private readonly IOrganizationService inner;
    internal Func<OrganizationRequest, OrganizationResponse?>? Dispatch { get; set; }
    internal Action<Entity>? OnCreate { get; set; }
    internal string? FailCreateTable { get; set; }
    internal bool WorkKeyActive { get; set; } = true;
    internal bool WorkConcurrencyEnabled { get; set; } = true;
    internal Guid ActorId { get; set; }
    internal Guid RoleId { get; set; }
    internal Guid CandidateId { get; set; }
    internal bool CandidateWriteAccess { get; set; } = true;

    internal SyntheticSdkBoundary(IOrganizationService inner) => this.inner = inner;

    public Guid Create(Entity entity)
    {
        OnCreate?.Invoke(entity);
        if (entity.LogicalName == FailCreateTable)
            throw new InvalidOperationException("SYNTHETIC_CREATE_FAULT");
        return inner.Create(entity);
    }

    public void Update(Entity entity) => inner.Update(entity);
    public void Delete(string entityName, Guid id) => inner.Delete(entityName, id);
    public void Associate(string entityName, Guid entityId, Relationship relationship,
        EntityReferenceCollection relatedEntities) => inner.Associate(entityName, entityId, relationship, relatedEntities);
    public void Disassociate(string entityName, Guid entityId, Relationship relationship,
        EntityReferenceCollection relatedEntities) => inner.Disassociate(entityName, entityId, relationship, relatedEntities);
    public Entity Retrieve(string entityName, Guid id, ColumnSet columnSet) => inner.Retrieve(entityName, id, columnSet);
    public EntityCollection RetrieveMultiple(QueryBase query)
    {
        if (query is QueryExpression expression && expression.EntityName == "role")
        {
            var roleCondition = expression.Criteria.Conditions.SingleOrDefault(
                condition => condition.AttributeName == "roleid" &&
                    condition.Operator == ConditionOperator.Equal);
            var direct = expression.LinkEntities.SingleOrDefault(link => link.LinkToEntityName == "systemuserroles");
            var userCondition = direct?.LinkCriteria.Conditions.SingleOrDefault(
                condition => condition.AttributeName == "systemuserid" &&
                    condition.Operator == ConditionOperator.Equal);
            var authorized = RoleId != Guid.Empty && ActorId != Guid.Empty &&
                roleCondition?.Values.Count == 1 && Equals(roleCondition.Values[0], RoleId) &&
                userCondition?.Values.Count == 1 && Equals(userCondition.Values[0], ActorId);
            return new EntityCollection(authorized
                ? new[] { new Entity("role", RoleId) }.ToList()
                : new List<Entity>());
        }
        if (query is QueryExpression schedule && schedule.EntityName == "os_sr_intv" &&
            schedule.Criteria.Conditions.Any(condition => condition.Operator == ConditionOperator.In))
        {
            var inCondition = schedule.Criteria.Conditions.Single(condition => condition.Operator == ConditionOperator.In);
            var remaining = new QueryExpression(schedule.EntityName)
            {
                ColumnSet = schedule.ColumnSet
            };
            foreach (var condition in schedule.Criteria.Conditions.Where(condition => condition != inCondition))
                remaining.Criteria.Conditions.Add(condition);
            var matches = inner.RetrieveMultiple(remaining).Entities.Where(row =>
            {
                var option = row.GetAttributeValue<OptionSetValue>(inCondition.AttributeName);
                return option != null && inCondition.Values.Cast<object>().Any(value => Equals(value, option.Value));
            }).Take(schedule.TopCount ?? int.MaxValue).ToList();
            return new EntityCollection(matches);
        }
        return inner.RetrieveMultiple(query);
    }

    public OrganizationResponse Execute(OrganizationRequest request)
    {
        var dispatched = Dispatch?.Invoke(request);
        if (dispatched != null) return dispatched;
        if (request is RetrievePrincipalAccessRequest access)
        {
            var response = new RetrievePrincipalAccessResponse();
            response.Results["AccessRights"] = CandidateWriteAccess &&
                access.Principal.LogicalName == "systemuser" && access.Principal.Id == ActorId &&
                access.Target.LogicalName == "os_sr_cand" && access.Target.Id == CandidateId
                ? AccessRights.ReadAccess | AccessRights.WriteAccess : AccessRights.None;
            return response;
        }
        if (request is RetrieveEntityRequest entity && entity.LogicalName == "os_sr_bkw")
        {
            var metadata = new EntityMetadata { LogicalName = entity.LogicalName };
            typeof(EntityMetadata).GetProperty("IsOptimisticConcurrencyEnabled")!
                .SetValue(metadata, WorkConcurrencyEnabled);
            var response = new RetrieveEntityResponse();
            response.Results["EntityMetadata"] = metadata;
            return response;
        }
        if (request is RetrieveEntityKeyRequest key && key.EntityLogicalName == "os_sr_bkw" &&
            key.LogicalName == "os_sr_bkw_ak_corid")
        {
            var metadata = new EntityKeyMetadata
            {
                LogicalName = key.LogicalName,
                KeyAttributes = new[] { "os_sr_bkw_corid" }
            };
            typeof(EntityKeyMetadata).GetProperty("EntityLogicalName")!.SetValue(metadata, key.EntityLogicalName);
            typeof(EntityKeyMetadata).GetProperty("EntityKeyIndexStatus")!.SetValue(metadata,
                WorkKeyActive ? EntityKeyIndexStatus.Active : EntityKeyIndexStatus.Pending);
            var response = new RetrieveEntityKeyResponse();
            response.Results["EntityKeyMetadata"] = metadata;
            return response;
        }
        return inner.Execute(request);
    }
}
