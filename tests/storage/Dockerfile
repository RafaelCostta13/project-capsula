FROM python:3.13.13-slim
RUN pip install --no-cache-dir 'boto3==1.42.97' 'botocore==1.42.97' \
    's3transfer==0.16.0' 'jmespath==1.1.0' 'python-dateutil==2.9.0.post0' \
    'six==1.17.0' 'urllib3==2.6.3'
WORKDIR /test
COPY s3_test.py .
USER 65534:65534
ENTRYPOINT ["python", "s3_test.py"]
