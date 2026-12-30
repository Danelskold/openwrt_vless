def profile_label: (.remarks // .remark // .name // "") | ascii_downcase;
def candidates: [.[] | select((profile_label | contains($label)) and (((profile_label|contains("vision")) or (profile_label|contains("test")))|not)) | .outbounds[]? | select(.protocol=="vless")];
(candidates) as $named |
(if ($named|length)>0 then $named[0] else ([.[]|.outbounds[]?|select(.protocol=="vless" and .settings.address==$oldip)][0]) end) |
select(. != null) |
.tag=$tag |
del(.streamSettings.sockopt.interface)
