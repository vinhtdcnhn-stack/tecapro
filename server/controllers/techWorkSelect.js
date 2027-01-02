// Câu SELECT dùng chung cho việc của phòng (tech_work_task) — tách khỏi
// techWorkTaskController để controller trạng thái/xác nhận trả cùng hình dạng dữ liệu.
export const BASE_SELECT = `
  SELECT
    t.id, t.department_id, t.team_id, tm.name AS team_name, tm.code AS team_code,
    t.title, t.description, t.instructions, t.priority, t.start_date, t.due_date, t.status,
    t.task_code,
    -- Cây việc (tối đa 3 cấp): tên cha/ông luôn trả để người làm việc con biết việc thuộc đâu.
    t.parent_id, p.title AS parent_title, gp.title AS grandparent_title,
    (1 + (p.id IS NOT NULL)::int + (gp.id IS NOT NULL)::int) AS level,
    (SELECT COUNT(*) FROM tech_work_task c WHERE c.parent_id = t.id AND c.status <> 'Hủy')::int AS child_count,
    (SELECT COUNT(*) FROM tech_work_task c WHERE c.parent_id = t.id AND c.status = 'Hoàn thành'
        AND NOT c.completion_pending)::int AS child_done_count,
    t.created_by, cb.full_name AS created_by_name, t.completed_at,
    t.completion_pending, t.completion_requested_by, rb.full_name AS completion_requested_by_name,
    t.completion_requested_at, t.completion_approved_by, ab.full_name AS completion_approved_by_name,
    t.completion_approved_at, t.completion_reject_reason, t.completion_reject_count,
    t.origin, t.customer_name, t.customer_contact,
    t.escalated, t.escalated_by, eb.full_name AS escalated_by_name,
    t.escalated_at, t.escalation_note, t.created_at, t.updated_at,
    (SELECT COUNT(*) FROM tech_work_task_attachment a WHERE a.task_id = t.id)::int AS attachment_count,
    (
      SELECT json_build_object(
        'entry_type', le.entry_type, 'content', le.content,
        'author_name', lau.full_name, 'created_at', le.created_at
      )
      FROM tech_work_entry le
      LEFT JOIN app_user lau ON lau.id = le.author_id
      WHERE le.task_id = t.id AND le.entry_type IN ('directive', 'decision')
      ORDER BY le.created_at DESC, le.id DESC
      LIMIT 1
    ) AS latest_directive,
    (
      SELECT json_build_object(
        'entry_type', re.entry_type, 'content', re.content,
        'author_name', rau.full_name, 'created_at', re.created_at
      )
      FROM tech_work_entry re
      LEFT JOIN app_user rau ON rau.id = re.author_id
      WHERE re.task_id = t.id AND re.entry_type = 'report'
      ORDER BY re.created_at DESC, re.id DESC
      LIMIT 1
    ) AS latest_report,
    COALESCE((
      SELECT json_agg(json_build_object(
        'id', asg.id, 'assignee_id', asg.assignee_id, 'assignee_name', au.full_name,
        'is_lead', asg.is_lead, 'accept_state', asg.accept_state,
        'instructions', asg.instructions, 'handoff_from', asg.handoff_from
      ) ORDER BY asg.is_lead DESC, au.full_name)
      FROM tech_work_assignment asg JOIN app_user au ON au.id = asg.assignee_id
      WHERE asg.task_id = t.id AND asg.is_active
    ), '[]') AS assignees
  FROM tech_work_task t
  LEFT JOIN tech_work_task p ON p.id = t.parent_id
  LEFT JOIN tech_work_task gp ON gp.id = p.parent_id
  LEFT JOIN tech_work_team tm ON tm.id = t.team_id
  LEFT JOIN app_user cb ON cb.id = t.created_by
  LEFT JOIN app_user eb ON eb.id = t.escalated_by
  LEFT JOIN app_user rb ON rb.id = t.completion_requested_by
  LEFT JOIN app_user ab ON ab.id = t.completion_approved_by
`
