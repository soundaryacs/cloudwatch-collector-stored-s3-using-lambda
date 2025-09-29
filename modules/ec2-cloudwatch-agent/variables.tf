variable "name_prefix" { 
    type = string 
    }
variable "subnet_id"   { 
    type = string 
    }
variable "vpc_id"      { 
    type = string 
    }
variable "instance_type" { 
    type = string 
    }
variable "key_name" { 
    type = string
    default = null 
    }
variable "cw_agent_config_json" { 
    type = string 
    }
