{% test valid_time(model, column_name, column_name_a) %}

    select 
        {{ column_name }},
        {{ column_name_a }}
    from {{ model }}
    where {{ column_name }} >= {{ column_name_a }}

{% endtest %}