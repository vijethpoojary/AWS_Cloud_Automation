# sudo yum update -y
# sudo yum install -y aws-cli
# aws --version
# mkdir -p ~/ec2-scheduler
# cd ~/ec2-scheduler
# sudo yum install -y cronie
# sudo systemctl start crond
# sudo systemctl enable crond
# sudo systemctl status crond
# mkdir -p config logs
# ls
# nano ~/ec2-scheduler/ec2_scheduler.sh
# date
# chmod +x ~/ec2-scheduler/ec2_scheduler.sh
# bash ~/ec2-scheduler/ec2_scheduler.sh

####Scripts starts here####

#!/bin/bash

# EC2 Instance Scheduler Script
# All variables in one place - User only needs to edit this section
# Automatic start/stop scheduling with cron

# AWS Credentials (set these)
AWS_ACCESS_KEY_ID="your_access_key_here"
AWS_SECRET_ACCESS_KEY="your_secret_key_here"
AWS_REGION="us-east-1"

# EC2 Instance IDs (multiple separated by space)
INSTANCE_IDS="i-1234567890abcdef0 i-0987654321fedcba0"

# Schedule Times (24-hour format HH:MM)
START_TIME="09:00"
STOP_TIME="18:00"

# Function: "start" to create schedule, "stop" to remove schedule
FUNCTION="start"


# Script configuration (do not modify)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${SCRIPT_DIR}/config"
LOG_DIR="${SCRIPT_DIR}/logs"
CRON_IDENTIFIER="EC2_SCHEDULER_AUTO"
LOG_FILE="${LOG_DIR}/ec2_scheduler.log"
SELF_SCRIPT="$0"



# Function to check and install cron if not present
check_cron() {
    if ! command -v crontab &> /dev/null; then
        log_message "crontab not found. Installing cronie package..."
        sudo yum install -y cronie
        sudo systemctl start crond
        sudo systemctl enable crond
        log_message "✓ cronie installed and started"
    fi
}

# Function to create necessary directories and files
setup_environment() {
    mkdir -p "${CONFIG_DIR}" "${LOG_DIR}"
    touch "${LOG_FILE}"
    check_cron
    log_message "Environment setup completed"
}

# Function to log messages with timestamp
log_message() {
    local message="$1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ${message}" | tee -a "${LOG_FILE}"
}

# Function to validate time format (HH:MM)
validate_time_format() {
    local time="$1"
    if ! [[ "${time}" =~ ^([0-1][0-9]|2[0-3]):[0-5][0-9]$ ]]; then
        log_message "ERROR: Invalid time format '${time}'. Use HH:MM (24-hour format)"
        return 1
    fi
    return 0
}

# Function to validate instance IDs
validate_instance_ids() {
    if [ -z "${INSTANCE_IDS}" ]; then
        log_message "ERROR: No instance IDs configured"
        return 1
    fi
    log_message "Instance IDs configured: ${INSTANCE_IDS}"
    return 0
}

# Function to validate AWS credentials
validate_aws_credentials() {
    if [ -z "${AWS_ACCESS_KEY_ID}" ] || [ -z "${AWS_SECRET_ACCESS_KEY}" ]; then
        log_message "ERROR: AWS credentials not configured"
        return 1
    fi
    
    if [ "${AWS_ACCESS_KEY_ID}" = "your_access_key_here" ] || [ "${AWS_SECRET_ACCESS_KEY}" = "your_secret_key_here" ]; then
        log_message "ERROR: AWS credentials are still using placeholder values. Update them in the script."
        return 1
    fi
    
    log_message "AWS credentials validated (Key ID: ${AWS_ACCESS_KEY_ID:0:5}****)"
    return 0
}

# Function to start EC2 instances
start_instances() {
    log_message "========== STARTING INSTANCES =========="
    log_message "Starting ${INSTANCE_IDS}"
    
    for instance in ${INSTANCE_IDS}; do
        log_message "Processing instance: ${instance}"
        
        # Export credentials for AWS CLI
        export AWS_ACCESS_KEY_ID
        export AWS_SECRET_ACCESS_KEY
        export AWS_DEFAULT_REGION="${AWS_REGION}"
        
        output=$(aws ec2 start-instances --instance-ids "${instance}" --region "${AWS_REGION}" 2>&1)
        status=$?
        
        if [ ${status} -eq 0 ]; then
            log_message "✓ Successfully sent START request for instance: ${instance}"
        else
            log_message "✗ ERROR starting instance ${instance}: ${output}"
        fi
    done
    
    log_message "========== START PROCESS COMPLETED =========="
}

# Function to stop EC2 instances
stop_instances() {
    log_message "========== STOPPING INSTANCES =========="
    log_message "Stopping ${INSTANCE_IDS}"
    
    for instance in ${INSTANCE_IDS}; do
        log_message "Processing instance: ${instance}"
        
        # Export credentials for AWS CLI
        export AWS_ACCESS_KEY_ID
        export AWS_SECRET_ACCESS_KEY
        export AWS_DEFAULT_REGION="${AWS_REGION}"
        
        output=$(aws ec2 stop-instances --instance-ids "${instance}" --region "${AWS_REGION}" 2>&1)
        status=$?
        
        if [ ${status} -eq 0 ]; then
            log_message "✓ Successfully sent STOP request for instance: ${instance}"
        else
            log_message "✗ ERROR stopping instance ${instance}: ${output}"
        fi
    done
    
    log_message "========== STOP PROCESS COMPLETED =========="
}

# Function to extract hours and minutes from time
extract_time_components() {
    local time="$1"
    local hour="${time%:*}"
    local minute="${time#*:}"
    
    # Convert to decimal (remove leading zeros)
    hour=$((10#${hour}))
    minute=$((10#${minute}))
    
    echo "${hour} ${minute}"
}

# Function to create cron schedule
create_schedule() {
    log_message "========== CREATING SCHEDULE =========="
    
    # Validate times
    if ! validate_time_format "${START_TIME}"; then
        log_message "ERROR: Invalid START_TIME format"
        return 1
    fi
    
    if ! validate_time_format "${STOP_TIME}"; then
        log_message "ERROR: Invalid STOP_TIME format"
        return 1
    fi
    
    # Extract time components
    read start_hour start_min <<< "$(extract_time_components "${START_TIME}")"
    read stop_hour stop_min <<< "$(extract_time_components "${STOP_TIME}")"
    
    log_message "Start time: ${START_TIME} (${start_hour}:${start_min})"
    log_message "Stop time: ${STOP_TIME} (${stop_hour}:${stop_min})"
    
    # Remove any existing cron jobs with this identifier
    remove_schedule_silent
    
    # Get current crontab (if exists) and add new jobs
    local cron_entry_start="${start_min} ${start_hour} * * * ${SELF_SCRIPT} execute_start # ${CRON_IDENTIFIER}_START"
    local cron_entry_stop="${stop_min} ${stop_hour} * * * ${SELF_SCRIPT} execute_stop # ${CRON_IDENTIFIER}_STOP"
    
    # Add new cron jobs
    (crontab -l 2>/dev/null; echo "${cron_entry_start}") | crontab -
    if [ $? -ne 0 ]; then
        log_message "ERROR: Failed to add START cron job"
        return 1
    fi
    
    (crontab -l 2>/dev/null; echo "${cron_entry_stop}") | crontab -
    if [ $? -ne 0 ]; then
        log_message "ERROR: Failed to add STOP cron job"
        return 1
    fi
    
    log_message "✓ Cron schedule created successfully"
    log_message "========== SCHEDULE DETAILS =========="
    log_message "Start: Daily at ${START_TIME}"
    log_message "Stop: Daily at ${STOP_TIME}"
    log_message "Instances: ${INSTANCE_IDS}"
    log_message "Region: ${AWS_REGION}"
    log_message "========== CRON JOBS =========="
    crontab -l | grep "${CRON_IDENTIFIER}" | tee -a "${LOG_FILE}"
    log_message "========== SCHEDULE CREATION COMPLETED =========="
    
    return 0
}

# Function to remove schedule silently (internal use)
remove_schedule_silent() {
    crontab -l 2>/dev/null | grep -v "${CRON_IDENTIFIER}" | crontab - 2>/dev/null
}

# Function to remove schedule
remove_schedule() {
    log_message "========== REMOVING SCHEDULE =========="
    
    local cron_before=$(crontab -l 2>/dev/null | grep "${CRON_IDENTIFIER}")
    
    if [ -z "${cron_before}" ]; then
        log_message "No existing schedule found to remove"
        log_message "========== REMOVAL COMPLETED =========="
        return 0
    fi
    
    remove_schedule_silent
    
    log_message "✓ Schedule removed successfully"
    log_message "Removed cron jobs:"
    echo "${cron_before}" | tee -a "${LOG_FILE}"
    log_message "========== REMOVAL COMPLETED =========="
    
    return 0
}

# Function to execute START action (called by cron)
execute_start() {
    start_instances
}

# Function to execute STOP action (called by cron)
execute_stop() {
    stop_instances
}

# Function to display current configuration
display_config() {
    echo "=========================================="
    echo "   EC2 INSTANCE SCHEDULER - CONFIGURATION"
    echo "=========================================="
    echo "AWS Region: ${AWS_REGION}"
    echo "Instance IDs: ${INSTANCE_IDS}"
    echo "Start Time: ${START_TIME}"
    echo "Stop Time: ${STOP_TIME}"
    echo "Function: ${FUNCTION}"
    echo "Script Location: ${SELF_SCRIPT}"
    echo "Config Directory: ${CONFIG_DIR}"
    echo "Log Directory: ${LOG_DIR}"
    echo "=========================================="
}

# Function to display usage information
display_usage() {
    echo "=========================================="
    echo "   EC2 INSTANCE SCHEDULER - USAGE"
    echo "=========================================="
    echo ""
    echo "Edit the USER CONFIGURATION section in the script:"
    echo ""
    echo "1. Set AWS_ACCESS_KEY_ID"
    echo "2. Set AWS_SECRET_ACCESS_KEY"
    echo "3. Set AWS_REGION"
    echo "4. Set INSTANCE_IDS (space-separated)"
    echo "5. Set START_TIME (HH:MM format)"
    echo "6. Set STOP_TIME (HH:MM format)"
    echo "7. Set FUNCTION to 'start' or 'stop'"
    echo ""
    echo "Then run: bash /path/to/ec2_scheduler.sh"
    echo ""
    echo "=========================================="
}

# Function to show logs
show_logs() {
    echo "=========================================="
    echo "   SHOWING RECENT LOGS"
    echo "=========================================="
    tail -50 "${LOG_FILE}"
}

#############################################
# MAIN EXECUTION
#############################################

main() {
    # Check if running with execute parameters from cron
    if [ "$1" = "execute_start" ]; then
        execute_start
        exit $?
    fi
    
    if [ "$1" = "execute_stop" ]; then
        execute_stop
        exit $?
    fi
    
    # Display configuration
    display_config
    echo ""
    
    # Setup environment
    setup_environment
    
    # Validate all inputs
    log_message "========== VALIDATION START =========="
    
    if ! validate_aws_credentials; then
        log_message "VALIDATION FAILED"
        exit 1
    fi
    
    if ! validate_instance_ids; then
        log_message "VALIDATION FAILED"
        exit 1
    fi
    
    log_message "✓ All validations passed"
    log_message "========== VALIDATION COMPLETED =========="
    echo ""
    
    # Execute function based on FUNCTION variable
    case "${FUNCTION}" in
        start)
            log_message "Starting scheduler setup..."
            if create_schedule; then
                log_message "SUCCESS: Scheduler started successfully"
                echo ""
                echo "✓ EC2 instances will automatically:"
                echo "  - START at ${START_TIME} daily"
                echo "  - STOP at ${STOP_TIME} daily"
                echo ""
                echo "To remove this schedule, edit FUNCTION='stop' and run again"
                exit 0
            else
                log_message "FAILED: Could not create schedule"
                exit 1
            fi
            ;;
        stop)
            log_message "Stopping scheduler and removing schedule..."
            if remove_schedule; then
                # Stop instances before removing schedule
                log_message "Stopping all instances..."
                stop_instances
                log_message "SUCCESS: Schedule removed and instances stopped"
                echo ""
                echo "✓ Schedule has been removed"
                echo "✓ All instances have been stopped"
                echo "✓ Instances will NO LONGER auto-start/stop"
                exit 0
            else
                log_message "FAILED: Could not remove schedule"
                exit 1
            fi
            ;;
        *)
            log_message "ERROR: Invalid FUNCTION value '${FUNCTION}'. Use 'start' or 'stop'"
            display_usage
            exit 1
            ;;
    esac
}

# Run main function
main "$@"